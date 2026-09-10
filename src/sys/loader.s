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
    ret

;;-----------------------------------------------------------------------------
;; sl_probe_128k (internal)
;;   sys_mem_detect is a no-op (its test byte lands outside the window -- see
;;   sys/mem.s). Probe here instead, in-window, save/restore: stash the byte
;;   at 0x4000 (start of _CODE), write 0xAA there, use the stub to copy a
;;   0x55 byte INTO bank 0 at 0x4000, read 0x4000 back from normal RAM.
;;     0xAA still there -> the bank write went somewhere independent -> 128K
;;     0x55            -> bank aliases normal RAM -> 64K
;;   Restores the saved byte either way. On 64K: red border + HALT.
;;   Sets sys_mem_is_128k on success.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sl_probe_128k:
    call sys_mem_init                 ;; install the 0x0200 stub (plain LDIR)

    ld a, (0x4000)
    ld (sl_saved_4000), a             ;; save

    ld a, #0xAA
    ld (0x4000), a                    ;; marker in normal RAM

    ld a, #0x55
    ld (sl_probe_src), a
    ld a, #1
    ld (sys_mem_is_128k), a           ;; force so copy_to_bank will act
    xor a                             ;; bank 0
    ld hl, #sl_probe_src              ;; source (normal RAM, outside window)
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
slp_hang:
    halt
    jr slp_hang

slp_128k:
    ld a, #1
    ld (sys_mem_is_128k), a
    ret

sl_saved_4000: .db 0
sl_probe_src:  .db 0

;;-----------------------------------------------------------------------------
;; sl_blackout_palette (internal)
;;   Set all 16 pens AND the border to hardware black (Gate Array colour 0x14)
;;   so the VRAM churn while a file stages through 0xC000 is invisible.
;;   game_app_init reloads _g_palette0 afterwards.
;;   Modified: AF, BC
;;-----------------------------------------------------------------------------
sl_blackout_palette:
    ld bc, #LOADER_GA_PORT
    xor a                          ;; a = pen 0
slbp_loop:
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
sl_reconnect_amsdos:
    ei
    ld c, #LOADER_AMSDOS_ROM
    ld de, #LOADER_POOL_LOW
    ld hl, #LOADER_POOL_HIGH
    call 0xBCCE                     ;; KL INIT BACK
    ret
