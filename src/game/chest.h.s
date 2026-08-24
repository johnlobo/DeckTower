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
;;  game/chest.h.s — NODE_CHEST screen. app.s's gau_map routes NODE_CHEST
;;  here directly, same as NODE_REST/NODE_EVENT (not through game/node_
;;  placeholder.s, which now only handles MARKET).
;;
;;  DESIGN.md's loot table: "50% oro (15-35), 35% carta (rareza por pesos
;;  normales), 15% reliquia". No relic system exists yet (same gap noted in
;;  game/event.h.s for the "Altar Roto"/"Pacto Silencioso" events), so that
;;  15% is dropped and the remaining two outcomes rolled against their
;;  original weights (50 vs 35, i.e. a 1..85 roll: 1-50 gold, 51-85 card) —
;;  reliquias slot in as a third outcome here once game/relics.s exists.
;;  The card outcome draws uniformly from REWARD_POOL_START..+REWARD_POOL_
;;  SIZE-1 (game/reward.h.s), same simplification game/reward.s already
;;  makes for combat rewards ("rareza por pesos normales" would need a
;;  weighted table nothing in this codebase has yet).
;;
;;  No choice here (unlike EVENT_CHEST_TRAP in game/event.s, which is a
;;  designed enigma with a real risk/reward) — a dungeon chest just opens:
;;  one state, roll + apply immediately, show the result, any key -> map
;;  (node consumed).
;;==============================================================================

CHEST_GOLD_MIN = 15   ;; DESIGN.md: "50% oro (15-35)"
CHEST_GOLD_SPAN = 21  ;; rand(0-20) + 15 = 15..35

CHEST_TITLE_Y     = 28   ;; matches event.h.s's EVENT_TITLE_Y band
CHEST_TITLE_PEN   = 10   ;; sys/text.s's swap-colour index (NOT a PALETTE0
                           ;; firmware pen) — 10 = Sky Blue, matches
                           ;; event.h.s's EVENT_TITLE_PEN

CHEST_GOLD_Y      = 100  ;; centred result line, gold outcome only

CHEST_CARD_Y      = 70   ;; card art top, card outcome only
CHEST_CARD_X      = 36   ;; (80-S_CARDS_WIDTH)/2, centred
CHEST_CARD_LABEL_Y = 115 ;; "NEW CARD:" one line above the description
CHEST_CARD_DESC_Y = 125

CHEST_HINT_Y      = 180
