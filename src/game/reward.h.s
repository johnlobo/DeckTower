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

REWARD_CARD_X0   = 4     ;; bytes
REWARD_CARD_SPACING = 20 ;; bytes between EACH of the 4 options (3 cards +
                          ;; SKIP) — same spacing for all 4, per user
                          ;; direction. Last slot (SKIP, index 3) sits at
                          ;; 4+60=64, fits an 8px-wide label under 80.

;; Full-page layout, top to bottom, per user direction: "REWARD" title
;; (sky blue, centred) at the very top, then "GOLD FOUND: n", then a
;; centred "CHOOSE A CARD" subtitle, then the card row (lowered to make
;; room for the two new header lines above it).
REWARD_TITLE_Y    = 8    ;; "REWARD"
REWARD_TITLE_PEN  = 10   ;; sys/text.s swap-colour index — 10 = Sky Blue
                          ;; (NOT a PALETTE0 firmware pen, see market.h.s)
REWARD_GOLD_Y     = 20   ;; "GOLD FOUND: n"
REWARD_SUBTITLE_Y = 30   ;; "CHOOSE A CARD", centred

REWARD_CARD_Y    = 70    ;; px — lowered from 60 to fit the two header
                          ;; lines above it
REWARD_ARROW_Y   = 53    ;; px — just above the card row (REWARD_CARD_Y -
                          ;; S_ARROW_HEIGHT(17), same zero-gap convention
                          ;; as before)

;; SKIP's text is now top-aligned at REWARD_CARD_Y — same height as the 3
;; real cards' art — instead of vertically centred against the card row,
;; per user direction ("misma altura skip y el grafico"), so its icon
;; (market.png frame 0, the exit icon reused here) sits right below it in
;; roughly the same vertical band as the card art.
REWARD_SKIP_IMG_Y = 80   ;; REWARD_CARD_Y+9px text+1px gap
REWARD_SKIP_IMG_X = 60   ;; centred under the SKIP text: skip_text_x(64) -
                          ;; (S_MARKET_WIDTH(16)-skip_text_width(8))/2

REWARD_DESC_Y    = 125   ;; below both the card row (70+42=112) and the
                          ;; SKIP icon (80+41=121) — its own erase call
                          ;; spans the full screen width, so it must clear
                          ;; below whichever of the two is taller
REWARD_HINT_Y    = 180
