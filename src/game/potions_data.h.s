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
;;  game/potions_data.h.s — the 8-potion catalog from design/potions.md.
;;  Same shape as game/cards_data.h.s/.s (id-indexed word tables consumed by
;;  sys_bytecode_run), reused by game/run.s (inventory), game/combat.s
;;  (in-combat use), game/inventory.s (out-of-combat use), game/market.s
;;  (5th offer slot), game/reward.s (post-combat drop).
;;
;;  gc_potion_out_of_combat[id] = 1 for potions game/inventory.s's overlay
;;  is allowed to use (only Cantimplora, id 7); everything else is
;;  combat-only and game/inventory.s refuses to run it, per design spec.
;;==============================================================================

.include "sys/bytecode.h.s"

POTIONS_COUNT = 8

POTION_MARKET_PRICE = 25   ;; gold, fixed, every potion (design spec)
POTION_INVENTORY_MAX = 3

POTION_EMPTY = 0xFF   ;; run_potions[] slot value meaning "no potion here"
