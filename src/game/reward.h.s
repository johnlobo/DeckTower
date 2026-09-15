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
;;  game/reward.h.s — post-combat reward screen (NODE_COMBAT/ELITE/BOSS wins
;;  only — chests get their own separate loot table later, per DESIGN.md,
;;  not this screen). Gold (DESIGN.md's table: normal 5-10, elite 15-20,
;;  boss 40-50) is added to run_gold automatically; the player then picks
;;  one of 3 offered cards, or a 4th selectable SKIP option (all via Left/
;;  Right + Space — Esc is also still bound to skip, as a shortcut) —
;;  either way game/run.s's run_deck is what actually keeps a taken card,
;;  not combat_deck (rebuilt fresh from run_deck every fight, see combat.s).
;;
;;  The 3 offered cards are drawn from ids REWARD_POOL_START..REWARD_POOL_
;;  START+REWARD_POOL_SIZE-1 — game/cards_data.s's real 25-card pool (ids
;;  3-27; ids 0-2 are the starter deck, deliberately excluded so Slash/
;;  Guard/Charge can't show up as a "reward").
;;==============================================================================

REWARD_POOL_START = 3    ;; game/cards_data.s: ids 0-2 are the starter deck
REWARD_POOL_SIZE  = 25

REWARD_CARD_X0   = 14     ;; bytes — was 16, -2 bytes (4px) per user
                          ;; direction. Still clears the generic
                          ;; background's 8px-wide (4-byte) left border
                          ;; column (assets/maps/generic.tmx)
REWARD_CARD_SPACING = 14 ;; bytes between EACH of the 4 options (3 cards +
                          ;; SKIP) — same spacing for all 4, per user
                          ;; direction. Was 20; tightened so the 4 options
                          ;; sit further from the right border: last slot
                          ;; (SKIP, index 3) now at 4+54=58, ends at 66,
                          ;; comfortably inside the border at byte 76.

;; Full-page layout, top to bottom, per user direction: topbar, "REWARD"
;; title (sky blue, centred), then "GOLD FOUND: n", then a centred "CHOOSE
;; A CARD" subtitle, then the card row. Every Y below is +14px over what it
;; used to be (REWARD_HINT_Y — the last line — excepted, per user
;; direction) so the whole page clears the topbar AND the generic
;; background's own 8px top border row (assets/maps/generic.tmx via
;; game_draw_generic_background, game/ui.s) — same reasoning as combat's
;; own TOPBAR_Y tuning. The +14 is uniform so every existing gap between
;; elements (title->gold, arrow->card row, skip icon->desc, ...) stays
;; exactly what it was.
REWARD_TITLE_Y    = 30   ;; "REWARD" — was 8
REWARD_TITLE_PEN  = 10   ;; sys/text.s swap-colour index — 10 = Sky Blue
                          ;; (NOT a PALETTE0 firmware pen, see market.h.s)
REWARD_GOLD_Y     = 44   ;; "GOLD FOUND: n" — was 20
REWARD_SUBTITLE_Y = 66   ;; "CHOOSE A CARD", centred — was 30

REWARD_CARD_Y    = 96    ;; px — was 70
REWARD_ARROW_Y   = 79    ;; px — just above the card row (REWARD_CARD_Y -
                          ;; S_ARROW_HEIGHT(17), same zero-gap convention
                          ;; as before) — was 53

;; SKIP's text is now top-aligned at REWARD_CARD_Y — same height as the 3
;; real cards' art — instead of vertically centred against the card row,
;; per user direction ("misma altura skip y el grafico"), so its icon
;; (market.png frame 0, the exit icon reused here) sits right below it in
;; roughly the same vertical band as the card art.
REWARD_SKIP_IMG_Y = 102   ;; REWARD_CARD_Y+9px text+1px gap — was 80
REWARD_SKIP_IMG_X = 56   ;; was 58, -2 bytes (4px) per user direction —
                          ;; same shift as REWARD_CARD_X0, so this still
                          ;; equals REWARD_CARD_X0+REWARD_CARD_SPACING*3
                          ;; (the SKIP slot's grid position, same as the
                          ;; selection arrow uses). The SKIP text now
                          ;; centres UNDER this fixed icon x instead (see
                          ;; game_reward_draw_all) — was the other way
                          ;; round before (icon centred under a fixed text
                          ;; x), per user direction.

REWARD_DESC_Y    = 157   ;; below both the card row and the SKIP icon —
                          ;; its own erase call spans the full screen
                          ;; width, so it must clear below whichever of
                          ;; the two is taller — was 125
REWARD_HINT_Y    = 185   ;; last line — was 180, +5px per user direction
