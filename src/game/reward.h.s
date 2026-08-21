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

REWARD_CARD_Y    = 60    ;; px
REWARD_CARD_X0   = 4     ;; bytes
REWARD_CARD_SPACING = 20 ;; bytes between EACH of the 4 options (3 cards +
                          ;; SKIP) — same spacing for all 4, per user
                          ;; direction. Last slot (SKIP, index 3) sits at
                          ;; 4+60=64, fits an 8px-wide label under 80.
REWARD_ARROW_Y   = 41    ;; px — just above the card row
REWARD_TITLE_Y   = 8
REWARD_GOLD_Y    = 18
REWARD_DESC_Y    = 107   ;; just below the card row (60 + 41px tall + 6 gap)
REWARD_HINT_Y    = 180
