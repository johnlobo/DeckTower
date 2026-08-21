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
;;  game/node_placeholder.h.s — TEMP screen for MARKET/REST/EVENT/CHEST nodes,
;;  none of which have a real screen yet (per CLAUDE.md's "what's not built").
;;  Shows the topbar + the node's type name + "press any key" — pressing
;;  anything just confirms the move and returns to the map, same as a
;;  combat win minus the reward screen (these node types don't reward gold/
;;  cards the way combat does — that's THEIR own eventual mechanic, not
;;  built here).
;;==============================================================================

NODE_PLACEHOLDER_TITLE_Y = 90   ;; px, roughly vertical centre of the screen
NODE_PLACEHOLDER_HINT_Y  = 110
