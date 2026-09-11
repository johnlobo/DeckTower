;;-----------------------------------------------------------------------------
;;  game/ui.h.s -- constants for the banked card art. Comment + EQU only.
;;-----------------------------------------------------------------------------
CARDS_BANK          = 0        ;; extra RAM bank cards.bin is seeded into
CARDS_BANK_OFF      = 0x0000   ;; in-bank offset (cards.bin starts at bank 0
                                ;; offset 0). Not used anywhere -- gc_draw_card
                                ;; hardcodes 0 inline -- kept for consistency
                                ;; with PLAYER_BANK_OFF/NODES_BANK_OFF/
                                ;; ENEMIES_BANK_OFF/ICONS_BANK_OFF.
S_CARDS_FRAME_BYTES = 336      ;; S_CARDS_WIDTH(8) * S_CARDS_HEIGHT(42)

PLAYER_BANK          = 0        ;; extra RAM bank player.bin is seeded into
PLAYER_BANK_OFF      = 0x2800   ;; in-bank offset (after CARDS' 9744 B = 0x2610)
S_PLAYER_FRAME_BYTES = 320      ;; S_ACTOR_WIDTH(8) * S_ACTOR_HEIGHT(40); frame 0 only
