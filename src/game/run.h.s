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

.include "game/potions_data.h.s"

;;==============================================================================
;;  game/run.h.s — persistent state for the CURRENT run: gold and the
;;  player's real deck (survives between fights, unlike combat.s's
;;  combat_deck/discard/exhaust/hand, which are rebuilt fresh every fight
;;  FROM run_deck). No disk save yet (TECH.md's save.s, not built) — this
;;  is in-RAM only, reset on a new run (game_run_init_new).
;;
;;  Shape deliberately mirrors TECH.md's planned save-slot fields (mazo
;;  actual up to ~30, oro, ...) so wiring up save.s later is a straight
;;  copy, not a redesign.
;;==============================================================================

RUN_DECK_MAX = 30   ;; TECH.md: "mazo actual (lista de ids de carta, hasta ~30)"
