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

.module game_node_placeholder

.include "cpctelera.h.s"
.include "game/node_placeholder.h.s"
.include "game/map.h.s"          ;; NODE_MARKET/REST/EVENT/CHEST
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

gnp_title_ptr: .dw 0

gnp_s_market: .asciz "MARKET"
gnp_s_rest:   .asciz "REST"
gnp_s_event:  .asciz "EVENT"
gnp_s_chest:  .asciz "CHEST"
gnp_s_hint:   .asciz "PRESS ANY KEY TO CONTINUE"

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_node_placeholder_start
;;
;;  Entry point for MARKET/REST/EVENT/CHEST nodes — app.s's gau_map
;;  routes here instead of combat for these types (combat_encounter_type
;;  already holds the node's type by the time this runs). Sets
;;  _app_state=3; app.s dispatches to game_node_placeholder_update from
;;  there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_node_placeholder_start::
    ld a, (combat_encounter_type)
    cp #NODE_MARKET
    jr z, gnps_market
    cp #NODE_REST
    jr z, gnps_rest
    cp #NODE_EVENT
    jr z, gnps_event
    ld hl, #gnp_s_chest              ;; only remaining case reachable here
    jr gnps_have_string
gnps_market:
    ld hl, #gnp_s_market
    jr gnps_have_string
gnps_rest:
    ld hl, #gnp_s_rest
    jr gnps_have_string
gnps_event:
    ld hl, #gnp_s_event
gnps_have_string:
    ld (gnp_title_ptr), hl

    ld a, #3
    ld (_app_state), a

    call sys_render_clear_front_buffer
    call game_combat_draw_topbar     ;; gold/level/step/deck — none of it
                                      ;; is combat-only state, safe to
                                      ;; reuse outside a fight

    ld hl, (gnp_title_ptr)
    call sys_text_str_length         ;; a = length
    add a, a                         ;; *FONT_WIDTH (2 bytes/char)
    ld b, a
    ld a, #80
    sub b
    srl a                            ;; a = (80 - width) / 2, centred
    ld c, a
    ld b, #NODE_PLACEHOLDER_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (gnp_title_ptr)
    ld c, #0
    call sys_text_draw_string

    ld hl, #gnp_s_hint
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #NODE_PLACEHOLDER_HINT_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gnp_s_hint
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;;
;; game_node_placeholder_update
;;
;;  Called every frame while _app_state==3 (app.s). Any key confirms the
;;  move (game_map_confirm_move/mark_visited, same as a combat win) and
;;  returns to the map — no reward, this node type doesn't have one yet.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_node_placeholder_update::
    call cpct_isAnyKeyPressed_asm
    ret z                             ;; nothing pressed: wait

    ld a, #1
    ld (_app_space_locked), a        ;; same lock as combat's own win path —
                                      ;; stops this same held key instantly
                                      ;; re-triggering something on the map
    call game_map_confirm_move
    call game_map_mark_visited
    xor a
    ld (_app_state), a
    call sys_render_clear_front_buffer
    jp game_map_render_all
