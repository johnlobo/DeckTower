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
;;  game/market.h.s — NODE_MARKET screen (DESIGN.md: "cartas + pociones +
;;  eliminar carta del mazo, estilo StS clasico"). app.s's gau_map routes
;;  NODE_MARKET here directly now (game/node_placeholder.s no longer has
;;  any client — MARKET was its last one).
;;
;;  Potions (Task 7): a 5th offer slot, one random potion id
;;  (mkt_potion_id, game/potions_data.h.s's POTIONS_COUNT) per visit,
;;  fixed price POTION_MARKET_PRICE, bought into run_potions via
;;  game_run_add_potion — same buy flow as a card (mkt_buy_potion mirrors
;;  mkt_buy_card), except a full inventory shows mkt_s_msg_inventory_full
;;  instead of deducting gold/marking it sold.
;;
;;   MARKET_STATE_BROWSE — MARKET_ITEM_COUNT (7) selectable items in two
;;                         rows: 4 card offers + 1 potion offer (row 1,
;;                         MARKET_CARD_Y, MARKET_ITEM_POTION last) +
;;                         REMOVE CARD/LEAVE (row 2, MARKET_ROW2_Y).
;;                         Left/Right cycles through all 7 in index order
;;                         (crossing rows is just index 4->5). Space buys/
;;                         activates the current item.
;;   MARKET_STATE_REMOVE_PICKER — paginated grid over the WHOLE run_deck
;;                         (unlike rest.s's picker, no upgrade filter —
;;                         every card is a valid removal target), same
;;                         layout convention as rest.s's REST_STATE_PICKER.
;;                         Space removes the picked card and pays for it
;;                         (game_run_remove_card + gold deducted +
;;                         run_market_removes incremented), Esc cancels
;;                         back to BROWSE without spending anything.
;;
;;  Card prices are by rarity band (DESIGN.md §73: common ~25, poco comun
;;  ~40, rara ~75) — looked up from the id ranges game/cards_data.h.s's
;;  header comment documents (3-16 common, 17-24 uncommon, 25-27 rare),
;;  there's no separate price table. Remove-card price starts at
;;  MARKET_REMOVE_BASE and grows by MARKET_REMOVE_STEP per use this run
;;  (run_market_removes, game/run.s) — DESIGN.md says "creciente cada uso"
;;  without giving the exact step, MARKET_REMOVE_STEP=20 is this
;;  implementation's choice.
;;==============================================================================

MARKET_OFFER_COUNT = 4    ;; distinct random cards offered per market visit

MARKET_PRICE_COMMON   = 25
MARKET_PRICE_UNCOMMON = 40
MARKET_PRICE_RARE     = 75
MARKET_REMOVE_BASE    = 40
MARKET_REMOVE_STEP    = 20

MARKET_STATE_BROWSE        = 0
MARKET_STATE_REMOVE_PICKER = 1

;; 5th offer slot (Task 7, potions): tried in the card row per the spec's
;; stated preference — it fits (see MARKET_CARD_SPACING below) so it never
;; moved to row 2. MARKET_ITEM_POTION sits right after the 4 card indices,
;; row 2 (REMOVE/LEAVE) shifted up by one to make room.
MARKET_ROW1_COUNT  = (MARKET_OFFER_COUNT+1)  ;; 4 cards + 1 potion, all in
                                               ;; the card row / Left-Right
                                               ;; cycle together
MARKET_ITEM_POTION = MARKET_OFFER_COUNT       ;; mkt_sel index for the 5th
                                               ;; (potion) row-1 slot
MARKET_ITEM_REMOVE = MARKET_ROW1_COUNT        ;; mkt_sel index for the
                                               ;; REMOVE CARD row-2 slot
MARKET_ITEM_LEAVE  = (MARKET_ROW1_COUNT+1)    ;; mkt_sel index for the
                                               ;; LEAVE row-2 slot
MARKET_ITEM_COUNT  = (MARKET_ROW1_COUNT+2)

MARKET_TITLE_Y   = 25      ;; was 14, 22 (+8px), 26 (+4px), now -1px per
                             ;; user direction (right below the topbar,
                             ;; y=2..11, still clears it)
MARKET_TITLE_PEN = 10      ;; sys/text.s swap-colour index — 10 = Sky Blue
                             ;; (NOT a PALETTE0 firmware pen, see event.h.s)

;; NOTE: title (26, ends 35) and the arrow row (32, see MARKET_ARROW_
;; ROW1_Y below) still OVERLAP by 3px — they used to be exactly zero-gap-
;; chained (title ended right where the arrow started); this round's
;; +4px applied equally to both, so the pre-existing 3px overlap carries
;; over unchanged. Flagged, not resolved here — re-check visually and say
;; which one should give way if it actually looks wrong.
MARKET_CARD_Y       = 49   ;; was 40, then 45 (+5px), now +4 more per user
                             ;; direction
MARKET_CARD_X0      = 9    ;; group start x — see MARKET_CARD_SPACING below
                             ;; for how the group's total width changed
                             ;; once the potion slot was added
;; Task 7: was 18 (4 cards only, group spanned 9..71). First tried 16 (5th
;; slot ending at 9+4*16+6=79) assuming the full 80-byte screen width was
;; usable — WRONG, confirmed by an actual emulator screenshot: the
;; generic-background node-screen frame (game_draw_generic_background)
;; draws a decorative border into roughly the last ~4 bytes of every row
;; (measured: border colour starts around byte 76, not byte 80 — the
;; existing 4-card layout never hit this since it topped out at byte 71).
;; Narrowed further to 14 so the potion slot AND its "SOLD" label (8
;; bytes wide, wider than the 6-byte icon) both clear that border with
;; margin: idx0=9,1=23,2=37,3=51 (card, +8=59), idx4=65 (potion, +6=71
;; normal / +8=73 "SOLD" — both <76). mkt_item_x's multiply loop is
;; shared by every row-1 index (cards AND the potion), so this one
;; constant places all 5.
MARKET_CARD_SPACING = 14
MARKET_PRICE_Y       = 94  ;; below the card art (49+S_CARDS_HEIGHT(42)=91) —
                             ;; was 85, then 90 (+5px), now +4 more per user
                             ;; direction (moves with the card group)
MARKET_SOLD_Y         = 94 ;; same line, used instead of the price once bought
MARKET_PRICE_PEN          = 8  ;; Bright Yellow (affordable)
MARKET_PRICE_PEN_LOCKED   = 4  ;; Bright Red (unaffordable)

MARKET_ARROW_ROW1_Y = 32   ;; MARKET_CARD_Y - S_ARROW_HEIGHT(17) = 49-17.
                             ;; Moves with MARKET_CARD_Y so the arrow keeps
                             ;; sitting right above the cards. No longer
                             ;; zero-gap below the title — see MARKET_
                             ;; TITLE_Y's own note above.

;; Row 2 (REMOVE CARD / LEAVE): per user direction, each option's column
;; (arrow/label/icon, market.png) is centred as a unit and the pair of
;; columns is distributed across the full 80-byte screen width — same
;; fixed two-column convention as rest.h.s's REST_OPTION_* (identical
;; numbers, since it's the same 80-byte-wide screen split the same way).
S_MARKET_WIDTH  = 13   ;; bytes (26px, mode 0) -- was 16 (32px); user
                        ;; redrew assets/sprites/market.png narrower/
                        ;; shorter so the two row-2 icons fit better
                        ;; (sheet 64x41 -> 52x33, still 2 frames side by
                        ;; side, see cfg/image_conversion.mk)
S_MARKET_HEIGHT = 33   ;; px -- was 41
MARKET_OPTION_COL_W    = 24
MARKET_OPTION_COL_GAP  = 8
MARKET_OPTION_COL0_X   = 12   ;; (80-(2*MARKET_OPTION_COL_W+MARKET_OPTION_COL_GAP))/2
MARKET_OPTION_COL1_X   = 44   ;; MARKET_OPTION_COL0_X+MARKET_OPTION_COL_W+MARKET_OPTION_COL_GAP
MARKET_OPTION_IMG_X0   = 17   ;; MARKET_OPTION_COL0_X+(MARKET_OPTION_COL_W-S_MARKET_WIDTH)/2 -- was 16
MARKET_OPTION_IMG_X1   = 49   ;; MARKET_OPTION_COL1_X+(MARKET_OPTION_COL_W-S_MARKET_WIDTH)/2 -- was 48
MARKET_OPTION_ARROW_X0 = 20   ;; MARKET_OPTION_COL0_X+(MARKET_OPTION_COL_W-S_ARROW_WIDTH(7))/2
MARKET_OPTION_ARROW_X1 = 52   ;; MARKET_OPTION_COL1_X+(MARKET_OPTION_COL_W-S_ARROW_WIDTH(7))/2

;; Vertical stack squeezed to fit market.png's icon (now 33px tall, was
;; 41) below row 2
;; within the 200px screen — DESC_Y moved up right after the price row
;; (it's blank whenever row 2 is selected anyway) so it no longer sits
;; in the icon's vertical band; MSG_Y/HINT_Y pushed below the icon.
MARKET_ARROW_ROW2_Y  = 109
MARKET_ROW2_Y        = 126   ;; both options on the SAME row (reward-style)
MARKET_OPTION_IMG_Y  = 136   ;; just below the row-2 label, per user direction

MARKET_DESC_Y   = 104      ;; selected card's "NAME: effect" (cards only) —
                             ;; blank whenever a row-2 item is selected.
                             ;; Was 100, then 103 (+3px); now +1px more per
                             ;; user direction (1px clear of MARKET_PRICE_Y,
                             ;; which ends at 103).
MARKET_MSG_Y    = MARKET_DESC_Y  ;; transient notice ("NOT ENOUGH GOLD",
                             ;; ...) — was 178, which sat right in the
                             ;; generic background's band (BAND_Y=176..184,
                             ;; game/ui.s's game_draw_band_background, now
                             ;; drawn on this screen too) with zero slack
                             ;; anywhere below it to move down into either
                             ;; (OPTION_IMG_Y's icon ends at exactly 177,
                             ;; HINT_Y starts at 188 — an 11px gap that a
                             ;; 8px band + a 9px message can't both fit in
                             ;; without overlapping something). Reusing
                             ;; MARKET_DESC_Y instead is safe, not just
                             ;; convenient: every mkt_show_msg call site
                             ;; fires only when DESC is either showing the
                             ;; exact card the message is about (row 1 —
                             ;; SOLD/NOT ENOUGH GOLD) or blank (row 2 items
                             ;; select nothing — mkt_draw_desc's own ret nc
                             ;; — DECK TOO SMALL), and mkt_buy_card already
                             ;; calls mkt_clear_msg then mkt_draw_desc right
                             ;; after a successful purchase — the two were
                             ;; already treated as one shared "info line"
                             ;; conceptually, just drawn at a different y
                             ;; by coincidence.
MARKET_HINT_Y   = 185      ;; was 188, then 186 (-2px), now -1px more per
                             ;; user direction (x also +4px, see mkt_draw_hint)

;; MARKET_STATE_REMOVE_PICKER: same grid convention as rest.h.s's
;; REST_STATE_PICKER, but indexing run_deck directly (cursor value IS the
;; run_deck index — no filtered indirection list needed, every card is a
;; valid removal candidate).
MARKET_PICK_COLS         = 6
MARKET_PICK_ROWS_MAX     = 3
MARKET_PICK_PAGE_SIZE    = MARKET_PICK_COLS*MARKET_PICK_ROWS_MAX  ;; = 18
MARKET_PICK_X0           = 4
MARKET_PICK_COL_SPACING  = 13
MARKET_PICK_CARD_Y0      = 14
MARKET_PICK_ROW_SPACING  = 50   ;; S_CARDS_HEIGHT(42) + box pad(4) + 4px gap
MARKET_PICK_BOX_WPAD     = 2
MARKET_PICK_BOX_HPAD     = 2
MARKET_PICK_PAGE_LABEL_Y = 2
MARKET_PICK_PAGE_LABEL_X = 56
MARKET_PICK_DESC_Y       = 160  ;; was 170 — the picker grid box ends at
                                 ;; ~157 (MARKET_PICK_CARD_Y0-HPAD/2 +
                                 ;; ROW_SPACING*(ROWS_MAX-1)+S_CARDS_HEIGHT
                                 ;; +BOX_HPAD), and BAND_Y (game/combat.h.s,
                                 ;; drawn on this screen now) starts at 176
                                 ;; — 170 put the description text (9px
                                 ;; tall) right into the band's top edge.
                                 ;; 160 clears both: 3px below the grid,
                                 ;; ends at 169, 7px above the band.
MARKET_PICK_HINT_Y       = 191

;; Potion offer slot (Task 7) — same sprite-dimension-pair convention this
;; codebase already uses everywhere (game/ui.s's game_draw_potion_slots,
;; game/inventory.s's inv_draw_one_icon): declared locally here too since
;; there's no shared .h.s for it.
S_POTIONS_WIDTH  = 6    ;; bytes (12px, mode 0)
S_POTIONS_HEIGHT = 16   ;; px
