;;-----------------------------------------------------------------------------
;;  loader.h.s -- disc-loader constants (see docs/superpowers/specs/
;;  2026-09-11-disc-loader-banking-design.md). Comment + EQU only, per the
;;  project's .h.s convention; the callable symbol is in globals.inc.
;;-----------------------------------------------------------------------------
LOADER_AMSDOS_ROM   = 7        ;; ROM select number of AMSDOS on the 6128
LOADER_POOL_LOW     = 0x0040   ;; lowest usable RAM byte passed to KL INIT BACK
LOADER_POOL_HIGH    = 0xABFF   ;; highest -- AMSDOS re-reserves ~0x500 down to 0xA700
LOADER_STAGE_ADDR   = 0xC000   ;; CAS IN DIRECT target (screen RAM, 14 KB free here at boot)
LOADER_HDRBUF_ADDR  = 0xF800   ;; CAS IN OPEN 2 KB header record buffer (last 2 KB of screen)
LOADER_STAGE_MAX    = 0x3800   ;; 14 KB -- payload ceiling per file

;; Gate Array port for palette / border writes
LOADER_GA_PORT      = 0x7F00
