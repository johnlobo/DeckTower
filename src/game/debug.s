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

;; game/debug.s -- see game/debug.h.s for what this is and how to use it.
;; The ENTIRE body below (everything but .module) is wrapped in
;; ".if DEBUG_ENABLED ... .endif": when DEBUG_ENABLED=0 (the default), the
;; assembler emits nothing at all for this file -- zero bytes in the build.

.module game_debug

.include "cpctelera.h.s"
.include "game/debug.h.s"
.include "game/map.h.s"          ;; NODE_MARKET/NODE_REST/NODE_EVENT/NODE_CHEST
.include "game/combat.h.s"       ;; pc_life/pc_max_life field offsets
.include "globals.inc"

.if DEBUG_ENABLED

.area _DATA

gdbg_deck_table:
    .db DEBUG_DECK_0, DEBUG_DECK_1, DEBUG_DECK_2, DEBUG_DECK_3
    .db DEBUG_DECK_4, DEBUG_DECK_5, DEBUG_DECK_6, DEBUG_DECK_7

.area _CODE

;;-----------------------------------------------------------------
;; game_debug_apply
;;   Called once from game_app_init, AFTER the normal boot sequence
;;   (fresh run, map generated, RNG seeded) has already run in full --
;;   this only overrides state and redirects into DEBUG_TARGET, it never
;;   replaces any of the normal init. See game/debug.h.s for what each
;;   DEBUG_* constant does.
;;   Input:
;;   Output:
;;   Modified: AF, BC, DE, HL, IX
;;-----------------------------------------------------------------
game_debug_apply::
    ld hl, #DEBUG_GOLD
    ld (run_gold), hl

    ld hl, #gdbg_deck_table
    ld de, #run_deck
    ld bc, #DEBUG_DECK_COUNT
    ldir
    ld a, #DEBUG_DECK_COUNT
    ld (run_deck_count), a

    ld a, #DEBUG_TARGET
    cp #DEBUG_TARGET_MAP
    ret z                              ;; stay on the map -- already drawn
                                        ;; by the normal boot sequence
    cp #NODE_MARKET
    jr z, gdbg_other
    cp #NODE_REST
    jr z, gdbg_other
    cp #NODE_EVENT
    jr z, gdbg_other
    cp #NODE_CHEST
    jr z, gdbg_other
    jr gdbg_combat                     ;; anything else: NODE_COMBAT/
                                        ;; NODE_ELITE/NODE_BOSS

;;-----------------------------------------------------------------
;; gdbg_other (internal) -- MARKET/REST/EVENT/CHEST, none of which need
;;   combat_encounter_type or an enemy, just the life override and their
;;   own *_start entry point (each already sets its own _app_state).
gdbg_other:
    call gdbg_set_life
    ld a, #DEBUG_TARGET
    cp #NODE_MARKET
    jr z, gdbg_go_market
    cp #NODE_REST
    jr z, gdbg_go_rest
    cp #NODE_EVENT
    jr z, gdbg_go_event
    jp game_chest_start                ;; only NODE_CHEST left
gdbg_go_market:
    jp game_market_start
gdbg_go_rest:
    jp game_rest_start
gdbg_go_event:
    jp game_event_start

;;-----------------------------------------------------------------
;; gdbg_combat (internal) -- NODE_COMBAT/NODE_ELITE/NODE_BOSS. Runs the
;;   same init + full-redraw sequence app.s's gau_enter_combat does for a
;;   real map encounter, with the enemy(ies) and life forced afterward.
gdbg_combat:
    ld a, #DEBUG_TARGET
    ld (combat_encounter_type), a
    ld a, #1
    ld (_app_state), a
    call game_combat_init              ;; picks a random enemy per node
                                        ;; type first -- overridden next
    call gdbg_set_life                 ;; must run AFTER game_combat_init,
                                        ;; which resets pc_state's life to
                                        ;; PC_START_LIFE (or whatever the
                                        ;; previous fight left it at)

    ld a, #DEBUG_ENEMY_ID
    ld b, #DEBUG_ENEMY_PAIR
    ld c, #DEBUG_ENEMY_ID_2
    call game_debug_force_enemy        ;; game/combat.s -- also .if-guarded

    call game_combat_draw_background
    call game_combat_draw_topbar
    call game_combat_draw_actors
    call game_combat_render_hand
    call game_combat_draw_desc
    call game_combat_draw_piles
    call game_combat_draw_intention
    call game_combat_draw_target_arrow
    call game_combat_draw_hud
    ld hl, #gc_turn_s_player
    jp gc_show_banner

;;-----------------------------------------------------------------
;; gdbg_set_life (internal)
;;   Modified: AF
gdbg_set_life:
    ld a, #DEBUG_LIFE
    ld (pc_state+pc_life), a
    ld a, #DEBUG_MAX_LIFE
    ld (pc_state+pc_max_life), a
    ret

.endif
