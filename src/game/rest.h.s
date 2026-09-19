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
;;  game/rest.h.s — NODE_REST screen (DESIGN.md: "cura vida o mejora una
;;  carta, estilo StS"). app.s's gau_map routes NODE_REST here directly
;;  (not through game/node_placeholder.s, which still handles MARKET/EVENT/
;;  CHEST). Three sub-screens, all within _app_state=4:
;;
;;   REST_STATE_CHOICE  — "HEAL" / "UPGRADE CARD" side by side (reward.s-
;;                        style horizontal layout, arrow sprite pointing
;;                        down at the selected one), Left/Right + Space.
;;   REST_STATE_PICKER  — every run_deck card NOT already upgraded, drawn
;;                        as a grid (REST_PICK_COLS per row) — Left/Right
;;                        moves the arrow cursor across the whole deck,
;;                        Space picks the current one, Esc back to CHOICE.
;;                        The current card's description shows at the
;;                        bottom (game/cards_data.s's gc_draw_card_desc).
;;                        If none are eligible, falls straight to
;;                        REST_STATE_NOTICE instead. Grid only has room
;;                        for REST_PICK_ROWS_MAX rows on screen — fine for
;;                        how large a deck gets this early, but cards
;;                        past that many aren't reachable (no scrolling
;;                        built yet).
;;   REST_STATE_CONFIRM — the picked card drawn twice (normal | upgraded)
;;                        side by side. Space confirms (sets CARD_UPGRADED_
;;                        BIT in that exact run_deck slot), Esc back to
;;                        PICKER (nothing applied).
;;   REST_STATE_RESULT  — "LIFE: before -> after" / "CARD UPGRADED!", any
;;                        key -> map (node consumed: game_map_confirm_move +
;;                        mark_visited, same convention as node_placeholder).
;;   REST_STATE_NOTICE  — "DECK FULLY UPGRADED", any key -> back to CHOICE
;;                        (node NOT consumed — no action was taken).
;;
;;  Per user direction: the upgrade flag stays PURELY VISUAL for now (see
;;  game/cards_data.h.s's CARD_UPGRADED_BIT comment) — no card's actual
;;  cost/bytecode differs when upgraded yet. Charge's old TEMP "always
;;  upgraded" flag (game/run.s) is removed now that real upgrading exists.
;;==============================================================================

.include "config.h.s"   ;; S_ARROW_WIDTH/HEIGHT — every consumer normally
                         ;; gets these transitively via globals.inc, but
                         ;; this header is also compiled standalone as its
                         ;; own object (build_config.mk globs every .h.s),
                         ;; and the REST_OPTION_ARROW_*/REST_ARROW_ERASE_W
                         ;; expressions below need S_ARROW_WIDTH directly
                         ;; (same gotcha as game/menu.h.s's own include)

REST_STATE_CHOICE  = 0
REST_STATE_PICKER  = 1
REST_STATE_CONFIRM = 2
REST_STATE_RESULT  = 3
REST_STATE_NOTICE  = 4

REST_HEAL_NUM   = 3     ;; heal = max_life * REST_HEAL_NUM / REST_HEAL_DEN
REST_HEAL_DEN   = 10    ;; (StS-style 30%, rounded down)

REST_TITLE_Y    = 38    ;; lowered + centred + sky blue, per user direction
                          ;; (was 16, +12, +10 more per user direction)
;; CHOICE screen's own "LIFE: n/max" Y — sits under the HEAL icon column
;; (topbar itself only shows gold/level/step/deck). Was 120, which the
;; REST_OPTION_IMG_Y icons (108-135) fully covered except the text's own
;; left/right edges poking out past the icon's narrower width — real bug,
;; user-reported ("hay una L y una O antes y despues del icono", the stray
;; ends of "LIFE:" and ".../n0" bleeding out from behind it). Moved below
;; the icon's bottom edge (135) to fix it. NOT shared with REST_STATE_
;; RESULT's own life line (REST_RESULT_LIFE_Y below, separate constant) —
;; the two screens' icon/layout needs diverged and a shared Y silently
;; broke RESULT's arrow centring the first time CHOICE's value changed for
;; icon clearance; keep them independent.
REST_LIFE_Y     = 138
REST_ARROW_Y    = 61    ;; lowered along with the options block below (was
                          ;; 51, +10 more per user direction)
REST_OPTION_Y   = 80    ;; both options on the SAME row (reward-style) (was
                          ;; 70, +10 more per user direction)
REST_HINT_Y     = 184   ;; was 180, +4 more per user direction — lands flush
                          ;; under the band (BAND_Y=176, 8px tall, now drawn
                          ;; on this screen too)
REST_HINT_X     = 6     ;; was a hardcoded 2 at both call sites, +4 per user
                          ;; direction; made symbolic

;; Per user direction: each option's column (arrow/label/icon, rest.png) is
;; centred as a unit, and the pair of columns is centred as a group on the
;; 80-byte-wide screen — replaces the old arrow==label shared-left-edge
;; layout, which stopped looking right once a wider icon was added below.
S_REST_WIDTH  = 17   ;; bytes (34px, mode 0) -- was 19 (38px); user
                      ;; redrew assets/sprites/rest.png narrower/shorter
                      ;; (sheet 76x31 -> 68x27, still 2 frames side by
                      ;; side, see cfg/image_conversion.mk)
S_REST_HEIGHT = 27   ;; px -- was 31
;; All of REST_OPTION_*/REST_ARROW_ERASE_* below are real expressions off
;; COL_W/COL_GAP/S_REST_WIDTH/S_ARROW_WIDTH now, not hand-typed literals
;; with a formula in the comment — this file has already gone stale once
;; from that pattern (S_REST_WIDTH's resize needed every one of these
;; recomputed by hand, see its own comment), no reason to let it happen
;; again.
REST_OPTION_COL_W   = 24   ;; bytes — fits "UPGRADE CARD" (12 chars * 2B) and
                             ;; S_REST_WIDTH, whichever content needs it
REST_OPTION_COL_GAP = 8
REST_OPTION_COL0_X  = (80-(2*REST_OPTION_COL_W+REST_OPTION_COL_GAP))/2
REST_OPTION_COL1_X  = REST_OPTION_COL0_X+REST_OPTION_COL_W+REST_OPTION_COL_GAP
REST_OPTION_IMG_Y   = 108  ;; just below the option label, lowered along with
                             ;; the rest of the options block, per user direction
                             ;; (was 85, +10, +8, +5 more per user direction).
                             ;; Icons span 108-135 -- REST_LIFE_Y (138) sits
                             ;; just clear of the bottom edge, see its own
                             ;; comment for the bug this used to cause.
REST_OPTION_IMG_X0  = REST_OPTION_COL0_X+(REST_OPTION_COL_W-S_REST_WIDTH)/2
REST_OPTION_IMG_X1  = REST_OPTION_COL1_X+(REST_OPTION_COL_W-S_REST_WIDTH)/2
REST_OPTION_ARROW_X0 = REST_OPTION_COL0_X+(REST_OPTION_COL_W-S_ARROW_WIDTH)/2
REST_OPTION_ARROW_X1 = REST_OPTION_COL1_X+(REST_OPTION_COL_W-S_ARROW_WIDTH)/2
REST_ARROW_ERASE_X  = REST_OPTION_ARROW_X0
REST_ARROW_ERASE_W  = REST_OPTION_ARROW_X1-REST_OPTION_ARROW_X0+S_ARROW_WIDTH

REST_CARD_Y       = 60   ;; still used by the CONFIRM screen's card pair
REST_CONFIRM_X0   = 20   ;; two cards side by side in the confirm screen
REST_CONFIRM_X1   = 44
REST_CONFIRM_LABEL_Y = 105 ;; "NORMAL" / "UPGRADED" labels below the pair
REST_DESC_Y       = 120  ;; CONFIRM screen only — PICKER has its own below;
                          ;; normal card's description ("NAME: effect")
REST_DESC_Y2      = 130  ;; upgraded card's description, one line below —
                          ;; both shown at once so the two can be compared

;; PICKER screen: paginated grid of eligible cards, REST_PICK_COLS per row
;; x REST_PICK_ROWS_MAX rows per page (REST_PICK_PAGE_SIZE total). No
;; title/life line here (see rest_draw_picker) -- reclaims vertical room.
;; Selection is a yellow box (sys_render_draw_box, same convention as
;; game/map.s's node selector) around the current card, not an arrow --
;; doesn't need a reserved strip above each row, unlike CHOICE's arrow.
;; Left/Right/Up/Down move the cursor linearly across the WHOLE eligible
;; list (no separate page key) -- Up/Down step by REST_PICK_COLS; crossing
;; a page boundary just triggers a full regrid of the newly-current page,
;; same as any other cursor move.
REST_PICK_COLS         = 6
REST_PICK_ROWS_MAX     = 3
REST_PICK_PAGE_SIZE    = REST_PICK_COLS*REST_PICK_ROWS_MAX  ;; = 18
REST_PICK_X0           = 4    ;; grid content is (COLS-1)*SPACING+CARD_WIDTH=
                                ;; 73 bytes wide, so X0=4 leaves ~3 bytes on
                                ;; the right too (80-73=7) -- was 1, which put
                                ;; nearly all the margin on the right, looking
                                ;; left-shifted
REST_PICK_COL_SPACING  = 13   ;; last col: 4+5*13=69, +S_CARDS_WIDTH(8)=77 <=80
REST_PICK_CARD_Y0      = 14   ;; leaves 2-11 for the page label (only drawn
                                ;; when there's more than one page) -- was 12,
                                ;; bumped +2 so the row-0 box top (Y0-HPAD/2)
                                ;; doesn't clip into the label's own rows
REST_PICK_ROW_SPACING  = 50   ;; S_CARDS_HEIGHT(42) + box pad(4) + 4px gap
REST_PICK_BOX_WPAD     = 2    ;; sys_render_draw_box's box is the card's own
REST_PICK_BOX_HPAD     = 2    ;; size plus this much (matches map.s's node
                                ;; selector proportions) -- was 6 then 4,
                                ;; trimmed again per user direction (still had
                                ;; 1px too much top/bottom) -- 1px pad/side now
REST_PICK_PAGE_LABEL_Y = 2
REST_PICK_PAGE_LABEL_X = 56
REST_PICK_DESC_Y       = 170
REST_PICK_HINT_Y       = 191  ;; tighter than REST_HINT_Y -- this screen's
                                ;; grid needs the extra rows of space

REST_RESULT_Y      = 82   ;; was 90, -4, -2 more per user direction ("sube
                            ;; 4px" then "sube 2px" la primera cadena)
REST_RESULT_LIFE_Y  = 120  ;; RESULT screen's own life line -- deliberately
                            ;; NOT the same constant as CHOICE's REST_LIFE_Y
                            ;; (138): this screen never draws the HEAL/
                            ;; UPGRADE icons REST_LIFE_Y was pushed down to
                            ;; clear, so it doesn't need that clearance and
                            ;; keeps its own original position instead.
;; Arrow between the message line (ends ~REST_RESULT_Y+FONT_HEIGHT(9)=91)
;; and REST_RESULT_LIFE_Y (120) -- vertically centred in that 29px gap,
;; horizontally centred on the 80-byte screen, per user direction.
REST_RESULT_ARROW_Y = 97   ;; 91+((120-91-S_ARROW_HEIGHT(17))/2)
REST_RESULT_ARROW_X = 36   ;; (80-S_ARROW_WIDTH(7))/2
