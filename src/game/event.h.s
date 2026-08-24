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
;;  game/event.h.s — NODE_EVENT screen (design/events.md's "Catalogo de
;;  enigmas"). app.s's gau_map routes NODE_EVENT here directly, same as
;;  NODE_REST (not through game/node_placeholder.s, which still handles
;;  MARKET/CHEST).
;;
;;  Only the two events out of design/events.md's 10-entry draft whose
;;  EVERY option maps onto state this engine actually has (gold via
;;  game/run.s, life/max_life via combat.h.s's pc_state) are wired in: no
;;  relic system, no curse system, no potion/market system, no permanent
;;  Strength/Dexterity stat, and no "remove a card from the deck" op exist
;;  yet, so any event needing those (Altar Roto, Fuente Envenenada,
;;  Mercader Errante, Restos de un Combatiente, Espejo Susurrante, Sala de
;;  Entrenamiento, Pacto Silencioso, Encrucijada de Runas) is left out
;;  until those systems land — see design/events.md for the full draft.
;;  event_table below picks one of the two uniformly at random.
;;
;;  EVENT_STATE_CHOICE — title, description, two options side by side
;;                       (reward.s/rest.s-style arrow above the selected
;;                       one), Left/Right + Space.
;;  EVENT_STATE_RESULT — outcome text, any key -> map (node consumed:
;;                       game_map_confirm_move + mark_visited, same
;;                       convention as node_placeholder/rest).
;;
;;  "Cofre Trampa" (event 0)'s life-loss option is clamped so pc_state+
;;  pc_life can never drop below 1 here — nothing outside combat currently
;;  checks for death (gau_defeat only fires from game_combat.s's own loop),
;;  so letting an event zero it out would leave the player alive on the map
;;  with 0 life and no way to trigger the defeat screen.
;;==============================================================================

EVENT_STATE_CHOICE = 0
EVENT_STATE_RESULT = 1

EVENT_COUNT = 2   ;; design/events.md's "Cofre Trampa" and "El Santuario
                   ;; Olvidado" — the only two fully implementable now

EVENT_CHEST_TRAP    = 0
EVENT_FORGOTTEN_SHRINE = 1

EVENT_CHEST_GOLD_MIN = 20   ;; design/events.md: "50% oro (20-30)"
EVENT_CHEST_LIFE_LOSS = 8   ;; design/events.md: "50% pierde 8 vida"
EVENT_SHRINE_STEAL_GOLD = 30 ;; design/events.md: "Roba las ofrendas -> 30 oro"

;; Vertical layout, spread across the screen below the topbar (y=2..11):
;; title, description, options and hint each get their own clearly
;; separated band rather than being bunched together (user direction).
EVENT_TITLE_Y   = 35
EVENT_DESC_Y    = 80
EVENT_ARROW_Y   = 108
EVENT_OPTION_Y  = 127
EVENT_HINT_Y    = 180

EVENT_TITLE_PEN = 10        ;; this number is not related with the palette, but the swap color
                            ;; implemented in text.s

;; The two options are centred as a PAIR (their combined width varies per
;; event — "STEAL OFFERINGS" vs "LEAVE" — so their x positions are computed
;; at draw time, not fixed constants; see event_calc_option_x). This gap
;; (bytes) is the only fixed part of that layout.
EVENT_OPTION_GAP = 8

EVENT_RESULT_Y  = 90
