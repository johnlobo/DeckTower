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
;;  game/enemies_data.h.s — Level 1's real enemy roster (design/enemies.md),
;;  replacing combat.s's old 4-enemy TEMP catalog. Only Level 1 (ids 0-7) is
;;  wired in — Levels 2/3 + the final boss aren't reachable yet (run_level
;;  always reads 1, no level-progression system exists), so their catalog
;;  entries aren't built here either; extend this file the same way once
;;  level progression lands, per the project's incremental-module practice.
;;
;;  Ids match assets/enemies.png's frame order exactly (see the "Orden de
;;  Sprites: Enemigos" reference sheet): 0-4 normal, 5-6 elite, 7 boss.
;;==============================================================================

ENEMIES_L1_COUNT = 8

;; Enemy id ranges within the Level 1 roster — used by game_combat_init's
;; encounter-type dispatch (game/combat.s) to pick random candidates.
ENEMY_L1_NORMAL_FIRST = 0
ENEMY_L1_NORMAL_COUNT = 5
ENEMY_L1_ELITE_FIRST  = 5
ENEMY_L1_ELITE_COUNT  = 2
ENEMY_L1_BOSS         = 7
