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

.module game_chest

.include "cpctelera.h.s"
.include "game/chest.h.s"
.include "game/combat.h.s"      ;; S_CARDS_WIDTH/HEIGHT
.include "game/cards_data.h.s"  ;; CARD_ID_MASK
.include "game/reward.h.s"      ;; REWARD_POOL_START/SIZE
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

chest_card_id: .db 0     ;; valid only when chest_got_card is set
chest_got_card: .db 0
chest_inv_was_open: .db 0  ;; set while the inventory overlay is open from
                            ;; this screen; game_chest_update waits for a
                            ;; full key-release after it closes before
                            ;; re-arming its own "any key confirms" check
                            ;; (whole-branch review finding: without this,
                            ;; the same Esc press that closed the overlay
                            ;; was still physically held on the very next
                            ;; frame and instantly confirmed the chest node)

chest_s_title:  .asciz "CHEST"
chest_s_found_prefix: .asciz "FOUND "
chest_s_gold_suffix:  .asciz " GOLD"
chest_s_new_card:     .asciz "NEW CARD:"
chest_s_press_key:    .asciz "PRESS ANY KEY"
chest_buf: .ds 20

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_chest_start
;;
;;  Entry point for NODE_CHEST — app.s's gau_map routes here directly, same
;;  as NODE_REST/NODE_EVENT. Rolls DESIGN.md's loot table (gold vs card —
;;  see chest.h.s for why the reliquia branch is missing), applies it, and
;;  draws the result. Sets _app_state=6; app.s dispatches to
;;  game_chest_update from there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_chest_start::
    ld a, #6
    ld (_app_state), a

    xor a
    ld (chest_got_card), a

    ld a, #84
    call sys_util_get_random_number  ;; 0..84
    cp #50                            ;; 0-49 (50 values): gold; 50-84: card
    jr nc, gcs_card

    ld a, #(CHEST_GOLD_SPAN-1)
    call sys_util_get_random_number
    add a, #CHEST_GOLD_MIN
    ld (chest_buf+10), a             ;; stash amount, same convention as
                                      ;; event.s's event_apply_chest
    ld l, a
    ld h, #0
    call game_run_add_gold

    ld hl, #chest_s_found_prefix
    ld de, #chest_buf
    call sys_text_str_copy
    ld a, (chest_buf+10)
    call gc_num2asc
    ld hl, #chest_s_gold_suffix
    call sys_text_str_copy
    xor a
    ld (de), a
    jr gcs_draw
gcs_card:
    ld a, #(REWARD_POOL_SIZE-1)
    call sys_util_get_random_number
    add a, #REWARD_POOL_START
    ld (chest_card_id), a
    call game_run_add_card
    ld a, #1
    ld (chest_got_card), a
gcs_draw:
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp chest_draw_result

;;-----------------------------------------------------------------
;; chest_draw_result (internal)
;;   Draws the centred "CHEST" title (Sky Blue, matches event.s), then
;;   either the "FOUND n GOLD" line or the new card's art+description, then
;;   the "press any key" hint.
;;   Modified: AF, BC, DE, HL
chest_draw_result:
    ld hl, #chest_s_title
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #CHEST_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #chest_s_title
    ld c, #CHEST_TITLE_PEN
    call sys_text_draw_string

    ld a, (chest_got_card)
    or a
    jr nz, cdr_card

    ld hl, #chest_buf
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #CHEST_GOLD_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #chest_buf
    ld c, #0
    call sys_text_draw_string
    jr cdr_hint

cdr_card:
    cpctm_screenPtr_asm de, 0xC000, CHEST_CARD_X, CHEST_CARD_Y
    ld a, (chest_card_id)
    call gc_draw_card

    ld hl, #chest_s_new_card
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #CHEST_CARD_LABEL_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #chest_s_new_card
    ld c, #0
    call sys_text_draw_string

    ld a, (chest_card_id)
    and #CARD_ID_MASK
    ld b, #CHEST_CARD_DESC_Y
    ld c, #2
    call gc_draw_card_desc

cdr_hint:
    ld hl, #chest_s_press_key
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #CHEST_HINT_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #chest_s_press_key
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;;
;; game_chest_update
;;
;;  Called every frame while _app_state==6 (app.s). Any key confirms the
;;  move and returns to the map — node consumed, same convention as
;;  node_placeholder/rest/event.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_chest_update::
    ld a, (chest_inv_was_open)
    or a
    jr z, gcu_check_i
    call cpct_isAnyKeyPressed_asm  ;; wait for full release before this
    ret nz                         ;; screen's "any key confirms" re-arms
    xor a
    ld (chest_inv_was_open), a
    ret
gcu_check_i:
    ld hl, #Key_I
    call cpct_isKeyPressed_asm
    or a
    jr z, gcu_no_inventory
    ld a, #1
    ld (chest_inv_was_open), a
    call game_inventory_open
    ret
gcu_no_inventory:
    call cpct_isAnyKeyPressed_asm
    ret z
    ld a, #1
    ld (_app_space_locked), a

    call game_map_confirm_move
    call game_map_mark_visited
    xor a
    ld (_app_state), a
    call game_draw_generic_background
    jp game_map_render_all
