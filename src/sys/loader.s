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
    call sl_reconnect_amsdos
    ret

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
