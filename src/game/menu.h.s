;;-----------------------------LICENSE NOTICE------------------------------------
;;
;;  This program is free software: you can redistribute it and/or modify
;;  it under the terms of the GNU Lesser General Public License as published by
;;  the Free Software Foundation, either version 3 of the License, or
;;  (at your option) any later version.
;;
;;  This program is distributed in the hope that it will be useful,
;;  but WITHOUT ANY WARRANTY; without even the implied warranty of
;;  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;;  GNU Lesser General Public License for more details.
;;
;;  You should have received a copy of the GNU Lesser General Public License
;;  along with this program.  If not, see <http://www.gnu.org/licenses/>.
;;-------------------------------------------------------------------------------

;;==============================================================================
;;  game/menu.h.s — main menu screen (_app_state=APP_STATE_MENU). Shown at
;;  boot (game/app.s's game_app_init, after the "GAME LOADED" prompt) and
;;  again any time a run ends from combat (Esc->Y abandon, or a real
;;  defeat) — see game/app.s's gau_defeat, which now lands here instead of
;;  going straight back to the map. "JUGAR" is the only place a run
;;  actually (re)starts: game_run_init_new + game_combat_init + game_map_
;;  init, the same trio game_app_init used to run unconditionally at boot.
;;
;;  Three internal sub-states, same convention as game/rest.s bundling
;;  CHOICE/PICKER/CONFIRM/RESULT/NOTICE under one _app_state:
;;   MENU_STATE_MAIN — background + "JUGAR"/"MAZO"/"AYUDA", arrow selector,
;;                     Left/Right + Space, same look as reward.s/rest.s's
;;                     CHOICE screens.
;;   MENU_STATE_DECK — read-only browser over the full CARDS_COUNT catalog
;;                     (design/cards.md's 28-card pool) — there's no run
;;                     deck yet at the main menu, so this shows every card
;;                     that exists, not "your" deck. Same paginated-grid
;;                     convention as rest.s's REST_STATE_PICKER, but the
;;                     grid index IS the card id directly (no filtered
;;                     indirection list — every id 0..CARDS_COUNT-1 is
;;                     shown, none excluded). Esc back to MAIN.
;;   MENU_STATE_HELP — static controls text. Any key back to MAIN.
;;==============================================================================

.include "config.h.s"   ;; S_ARROW_WIDTH/HEIGHT — every consumer normally
                         ;; gets these transitively via globals.inc, but
                         ;; this header is also compiled standalone as its
                         ;; own object (build_config.mk globs every .h.s),
                         ;; and the MENU_ARROW_* constants below need them
                         ;; directly (same gotcha as game/debug.h.s's own
                         ;; map.h.s include)

;; _app_state value app.s dispatches to game_menu_update with — 8, the
;; next free slot after market's 7 (0=map,1=combat,2=reward,4=rest,5=event,
;; 6=chest,7=market; 3 was never used).
APP_STATE_MENU = 8

MENU_STATE_MAIN = 0
MENU_STATE_DECK = 1
MENU_STATE_HELP = 2

MENU_ITEM_PLAY = 0
MENU_ITEM_DECK = 1
MENU_ITEM_HELP = 2
MENU_ITEM_COUNT = 3

;; MENU_STATE_MAIN layout — three text options, bottom-centred, same
;; three-equal-column convention as REST_OPTION_*/MARKET_OPTION_* (two
;; columns there, three here): each column is centred as a unit, the group
;; of three is centred on the 80-byte-wide screen. No icons per option —
;; menu02.png's background art already fills that role.
MENU_OPTION_COL_W  = 22   ;; fits "AYUDA"/"MAZO"/"JUGAR" (longest 5 chars =
                          ;; 10 bytes) with room either side for the arrow
MENU_OPTION_COL_GAP = 6
MENU_OPTION_COL0_X = 7    ;; (80-(3*MENU_OPTION_COL_W+2*MENU_OPTION_COL_GAP))/2
MENU_OPTION_COL1_X = 35   ;; MENU_OPTION_COL0_X+MENU_OPTION_COL_W+MENU_OPTION_COL_GAP
MENU_OPTION_COL2_X = 63   ;; MENU_OPTION_COL1_X+MENU_OPTION_COL_W+MENU_OPTION_COL_GAP
MENU_OPTION_Y      = 185  ;; bottom of the screen, per user direction
MENU_ARROW_Y        = 168 ;; MENU_OPTION_Y-S_ARROW_HEIGHT(17)
MENU_ARROW_COL0_X   = MENU_OPTION_COL0_X+((MENU_OPTION_COL_W-S_ARROW_WIDTH)/2)
MENU_ARROW_COL1_X   = MENU_OPTION_COL1_X+((MENU_OPTION_COL_W-S_ARROW_WIDTH)/2)
MENU_ARROW_COL2_X   = MENU_OPTION_COL2_X+((MENU_OPTION_COL_W-S_ARROW_WIDTH)/2)
MENU_ARROW_ERASE_X  = MENU_ARROW_COL0_X
MENU_ARROW_ERASE_W  = MENU_ARROW_COL2_X-MENU_ARROW_COL0_X+S_ARROW_WIDTH ;; was
                          ;; computed from MENU_OPTION_COL2_X (the text
                          ;; column's own x) instead of MENU_ARROW_COL2_X
                          ;; (the arrow's actual x, shifted right to centre
                          ;; under the column) — came up 7px short, leaving
                          ;; the AYUDA arrow's rightmost column undrawn on
                          ;; erase (real bug, user-reported)

;; MENU_STATE_DECK layout — same grid geometry as rest.h.s's REST_PICK_*/
;; market.h.s's MARKET_PICK_* (identical numbers: same 6x3 grid over the
;; same screen), drawn over the generic background (not menu02.png — the
;; art would clash with a dense card grid).
MENU_PICK_COLS         = 6
MENU_PICK_ROWS_MAX     = 3
MENU_PICK_PAGE_SIZE    = MENU_PICK_COLS*MENU_PICK_ROWS_MAX  ;; = 18 (28
                                                              ;; cards -> 2 pages)
MENU_PICK_X0           = 4
MENU_PICK_COL_SPACING  = 13
MENU_PICK_CARD_Y0      = 14
MENU_PICK_ROW_SPACING  = 50
MENU_PICK_BOX_WPAD     = 2
MENU_PICK_BOX_HPAD     = 2
MENU_PICK_PAGE_LABEL_Y = 2
MENU_PICK_PAGE_LABEL_X = 56
MENU_PICK_DESC_Y       = 160
MENU_PICK_HINT_Y       = 191

MENU_HELP_TITLE_Y  = 20
MENU_HELP_LINE_Y0  = 50
MENU_HELP_LINE_SPACING = 14
MENU_HELP_X        = 8
