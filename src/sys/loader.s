;;=============================================================================
;;  loader.s -- seeds the 128K extra RAM banks from disc at boot.
;;
;;  Called first thing in _main, BEFORE sys_system_disable_firmware, so the
;;  firmware Cassette Manager is still available. See the design doc for the
;;  full flow and the firmware register conventions.
;;=============================================================================
.module loader

.include "cpctelera.h.s"
.include "sys/loader.h.s"
.include "sys/mem.h.s"
.include "globals.inc"

.area _CODE_BOOT

;;-----------------------------------------------------------------------------
;; sys_loader_seed_banks
;;   Blackout the palette, reconnect AMSDOS, (probe 128K + seed banks -- added
;;   in later tasks), return. Runs with firmware alive.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sys_loader_seed_banks::
    call sl_blackout_palette
    call sl_probe_128k
    call sl_reconnect_amsdos
    call sl_seed_loop
    call sl_clear_screen
    ret

;;-----------------------------------------------------------------------------
;; sl_clear_screen (internal)
;;   Zeroes 0xC000-0xFFFF (screen RAM), which the seed loop used as staging
;;   for every payload's raw bytes (see LOADER_STAGE_ADDR). Without this, the
;;   staging area is left holding whatever the LAST payload's raw file bytes
;;   were — visible as coloured noise for one frame if the palette blackout
;;   and the real palette load (game_app_init's _g_palette0) ever race each
;;   other (user-reported: "basura en pantalla antes de GAME LOADED").
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sl_clear_screen::
    ld hl, #0xC000
    ld de, #0xC001
    ld bc, #0x3FFF
    ld (hl), #0
    ldir
    ret

;;-----------------------------------------------------------------------------
;; sl_seed_loop (internal)
;;   Walk sl_payload_table. Each row: 12-byte AMSDOS filename, 1 byte bank,
;;   2 bytes dest offset in bank. A zero first byte ends the table.
;;   Modified: AF, BC, DE, HL, IX
;;-----------------------------------------------------------------------------
SL_ROW_BYTES = 15

sl_seed_loop::
    ld ix, #sl_payload_table
slsl_next::
    ld a, 0(ix)
    or a
    ret z                              ;; end of table

    ;; --- CAS IN OPEN ---
    push ix
    ld b, #12                          ;; filename field is fixed 12 chars,
                                       ;; trailing spaces are fine for AMSDOS
    push ix
    pop hl                             ;; hl -> filename
    ld de, #LOADER_HDRBUF_ADDR
    call 0xBC77                        ;; CAS IN OPEN
    jr nc, sl_disc_error               ;; carry clear = failed

    ;; guard: the OPEN-reported length (BC) must fit the 14 KB staging window
    ;; at 0xC000 before CAS IN DIRECT streams it there. len > LOADER_STAGE_MAX
    ;; would overrun past 0xF800 into the header buffer / firmware -> abort.
    ld hl, #LOADER_STAGE_MAX
    or a                               ;; clear carry
    sbc hl, bc                         ;; carry set if BC > LOADER_STAGE_MAX
    jr c, sl_disc_error

    push bc                            ;; save logical length

    ;; re-apply the blackout right before every DIRECT read: on real hardware
    ;; (slower/more realistic disc timing than the dev emulator, where this
    ;; was first "confirmed fine" too quickly to catch it) AMSDOS's own disc
    ;; activity was observed to undo the one-shot blackout done earlier in
    ;; sys_loader_seed_banks, so the raw file bytes streaming into
    ;; LOADER_STAGE_ADDR (0xC000, screen RAM) became visible for a moment —
    ;; user-reported. Cheap (a few dozen OUT instructions) — do it every time
    ;; rather than track down which exact firmware call was responsible.
    call sl_blackout_palette

    ;; --- CAS IN DIRECT to the staging buffer ---
    ld hl, #LOADER_STAGE_ADDR
    call 0xBC83                        ;; CAS IN DIRECT

    ;; DIRECT itself also resets the GA ink registers (user-confirmed on
    ;; real hardware) -- without this, the palette stays broken from
    ;; right after DIRECT returns through CLOSE and into the NEXT file's
    ;; OPEN, since the only other blackout call is the one above (runs
    ;; BEFORE this DIRECT, not after). Close that whole window here.
    call sl_blackout_palette

    call 0xBC7A                        ;; CAS IN CLOSE
    call sl_blackout_palette           ;; belt-and-braces: CLOSE not yet
                                       ;; confirmed innocent either

    ;; --- copy staging -> bank ---
    pop bc                             ;; bc = length
    pop ix                             ;; ix -> current row
    ld a, 12(ix)                       ;; bank
    ld l, 13(ix)
    ld h, 14(ix)                       ;; hl = dest offset
    ld de, #0x4000
    add hl, de
    ex de, hl                          ;; de = 0x4000 + offset (dest in bank)
    ld hl, #LOADER_STAGE_ADDR          ;; source (normal RAM, outside window)
    call sys_mem_copy_to_bank
    jr c, sl_disc_error

    ld de, #SL_ROW_BYTES
    add ix, de
    jr slsl_next

sl_disc_error::
    ld bc, #LOADER_GA_PORT
    ld a, #0x10
    out (c), a
    ld a, #0x4C                        ;; bright red border
    out (c), a
    di
slde_hang::
    halt
    jr slde_hang

;;  filename: 12 bytes, space-padded (AMSDOS 8.3 with the dot). bank: 1 byte.
;;  offset: 2 bytes little-endian.
sl_payload_table::
    .ascii "CARDS.BIN   "
    .db 0                              ;; bank 0
    .dw 0x0000                         ;; offset 0
    .ascii "PLAYER.BIN  "
    .db 0                              ;; bank 0
    .dw 0x2800                         ;; offset (after CARDS' 9744 B)
    .ascii "NODES.BIN   "
    .db 1                              ;; bank 1
    .dw 0x2000                         ;; in-bank offset -> window 0x6000
    .ascii "ENEMIES.BIN "
    .db 1                              ;; bank 1
    .dw 0x0000                         ;; in-bank offset -> window 0x4000
    .ascii "ICONS.BIN   "
    .db 0                              ;; bank 0
    .dw 0x2C00                         ;; in-bank offset (after PLAYER's 640 B, 0x2A80)
    .ascii "COMBAT.BIN  "
    .db 0                              ;; bank 0
    .dw 0x2E30                         ;; in-bank offset (after ICONS' 560 B, 0x2C00+0x230)
    .db 0                              ;; terminator

;;-----------------------------------------------------------------------------
;; sl_probe_128k (internal)
;;   Probe here, in-window, save/restore: stash the byte at 0x4000 (start of
;;   _CODE), write 0xAA there, use the stub to copy a 0x55 byte INTO bank 0
;;   at 0x4000, read 0x4000 back from normal RAM.
;;     0xAA still there -> the bank write went somewhere independent -> 128K
;;     0x55            -> bank aliases normal RAM -> 64K
;;   Restores the saved byte either way. On 64K: red border + HALT.
;;   Sets sys_mem_is_128k on success.
;;   The 0x55 source byte for sys_mem_copy_to_bank lives at
;;   SYS_MEM_DET_PATTERN_ADDR (0x0213, sys/mem.h.s) -- fixed low RAM outside
;;   the 0x4000-0x7FFF banking window, reserved for exactly this purpose (see
;;   sys_mem_detect's docstring in sys/mem.s for the identical technique).
;;   MUST run before sl_seed_loop -- it writes bank 0 offset 0x4000 (window
;;   address) i.e. bank 0 byte 0 and does not restore it; sl_seed_loop
;;   overwrites that byte for real right after with CARDS.BIN's actual data.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sl_probe_128k::
    call sys_mem_init                 ;; install the 0x0200 stub (plain LDIR)

    ld a, (0x4000)
    ld (sl_saved_4000), a             ;; save

    ld a, #0xAA
    ld (0x4000), a                    ;; marker in normal RAM

    ld a, #0x55
    ld (SYS_MEM_DET_PATTERN_ADDR), a
    ld a, #1
    ld (sys_mem_is_128k), a           ;; force so copy_to_bank will act
    xor a                             ;; bank 0
    ld hl, #SYS_MEM_DET_PATTERN_ADDR  ;; source (normal RAM, outside window)
    ld de, #0x4000                    ;; dest offset -> window address 0x4000
    ld bc, #1
    call sys_mem_copy_to_bank         ;; writes 0x55 into bank 0 at 0x4000

    ld a, (0x4000)                    ;; read back from normal RAM
    ld b, a
    ld a, (sl_saved_4000)
    ld (0x4000), a                    ;; restore BEFORE branching
    ld a, b
    cp #0xAA
    jr z, slp_128k                    ;; marker survived -> independent bank

    ;; 64K -> red border, halt forever
    ld bc, #LOADER_GA_PORT
    ld a, #0x10
    out (c), a
    ld a, #0x4C                       ;; GA bright red (0x40 | 0x0C)
    out (c), a
    di
slp_hang::
    halt
    jr slp_hang

slp_128k::
    ld a, #1
    ld (sys_mem_is_128k), a
    ret

sl_saved_4000:: .db 0

;;-----------------------------------------------------------------------------
;; sl_blackout_palette (internal)
;;   Set all 16 pens AND the border to hardware black (Gate Array colour 0x14)
;;   so the VRAM churn while a file stages through 0xC000 is invisible.
;;   game_app_init reloads _g_palette0 afterwards.
;;   Modified: AF, BC
;;-----------------------------------------------------------------------------
sl_blackout_palette::
    ld bc, #LOADER_GA_PORT
    xor a                          ;; a = pen 0
slbp_loop::
    out (c), a                     ;; select pen a
    push af
    ld a, #0x54                    ;; GA hardware black (0x40 | 0x14)
    out (c), a
    pop af
    inc a
    cp #0x10
    jr c, slbp_loop
    ld a, #0x10                    ;; select border
    out (c), a
    ld a, #0x54
    out (c), a
    ret

;;-----------------------------------------------------------------------------
;; sl_reconnect_amsdos (internal)
;;   BASIC's RUN" launched us via MC START PROGRAM, which shut down every RSX
;;   and background ROM -- CAS IN * currently points at the cassette ROM.
;;   KL INIT BACK re-inits AMSDOS (ROM 7); it re-reserves 0xA700-0xABFF.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sl_reconnect_amsdos::
    ei
    ld c, #LOADER_AMSDOS_ROM
    ld de, #LOADER_POOL_LOW
    ld hl, #LOADER_POOL_HIGH
    call 0xBCCE                     ;; KL INIT BACK
    ret
