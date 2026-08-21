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

.module game_reward

.include "cpctelera.h.s"
.include "game/reward.h.s"
.include "game/combat.h.s"       ;; S_CARDS_WIDTH/HEIGHT, S_ARROW_WIDTH/HEIGHT
.include "game/cards_data.h.s"   ;; CARD_ID_MASK
.include "game/map.h.s"          ;; NODE_ELITE/NODE_BOSS
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

reward_card_ids: .ds 3
reward_sel::     .db 0
reward_gold_awarded: .dw 0
reward_input_locked: .db 0

reward_s_title: .asciz "CHOOSE A CARD"
reward_s_gold:  .asciz "GOLD FOUND: "
reward_s_hint:  .asciz "SPACE: CONFIRM"
reward_s_skip:  .asciz "SKIP"
reward_s_skip_desc: .asciz "TAKE NO CARD THIS TIME"
reward_buf: .ds 20
reward_desc_ptr: .dw 0
grdd_name_buf:  .ds 20
grdd_rest_ptr:   .dw 0
grdd_name_len:    .db 0
reward_cost_digit: .db 0
grd_card_id: .db 0
grd_card_x:  .db 0
grs_idx:       .db 0
grs_candidate: .db 0

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_reward_start
;;
;;  Awards gold (amount by combat_encounter_type, DESIGN.md's table),
;;  picks 3 DISTINCT card ids from
;;  the current test catalog, and draws the whole screen. Sets
;;  _app_state=2; app.s's game_app_update dispatches Left/Right/Space/Esc
;;  to game_reward_update from there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_reward_start::
    ld a, (combat_encounter_type)
    cp #NODE_ELITE
    jr z, grs_elite
    cp #NODE_BOSS
    jr z, grs_boss
    ld a, #5                        ;; normal: 5 + rand(0-5) = 5-10
    call sys_util_get_random_number
    add a, #5
    jr grs_gold_done
grs_elite:
    ld a, #5                        ;; elite: 15 + rand(0-5) = 15-20
    call sys_util_get_random_number
    add a, #15
    jr grs_gold_done
grs_boss:
    ld a, #10                       ;; boss: 40 + rand(0-10) = 40-50
    call sys_util_get_random_number
    add a, #40
grs_gold_done:
    ld l, a
    ld h, #0
    ld (reward_gold_awarded), hl
    call game_run_add_gold

    ;; pick 3 DISTINCT ids — retry on a duplicate against what's already
    ;; been picked (user-reported: same card offered 3 times). Small pool
    ;; (10) vs 3 picks means this always resolves fast.
    xor a
    ld (grs_idx), a
grs_pick_loop:
    ld a, #(REWARD_POOL_SIZE-1)
    call sys_util_get_random_number
    add a, #REWARD_POOL_START      ;; ids 0-2 are the starter deck, never offered
    ld (grs_candidate), a

    ld b, #0
    ld hl, #reward_card_ids
grs_check_loop:
    ld a, (grs_idx)
    cp b
    jr z, grs_check_ok               ;; checked against every slot filled so far
    ld a, (hl)
    ld c, a                          ;; c = an already-picked id
    ld a, (grs_candidate)
    cp c
    jr z, grs_pick_loop               ;; duplicate: retry with a new candidate
    inc hl
    inc b
    jr grs_check_loop
grs_check_ok:
    ld a, (grs_idx)
    ld hl, #reward_card_ids
    ld e, a
    ld d, #0
    add hl, de
    ld a, (grs_candidate)
    ld (hl), a
    ld a, (grs_idx)
    inc a
    ld (grs_idx), a
    cp #3
    jr nz, grs_pick_loop

    xor a
    ld (reward_sel), a
    ld (reward_input_locked), a
    ld a, #2
    ld (_app_state), a

    call sys_render_clear_front_buffer
    jp game_reward_draw_all

;;-----------------------------------------------------------------
;; game_reward_draw_all (internal)
;;   Full redraw: title, gold line, the 3 cards, the selection arrow, the
;;   selected card's description, and the key hint.
;;   Modified: AF, BC, DE, HL
game_reward_draw_all:
    ld b, #REWARD_TITLE_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_s_title
    ld c, #0
    call sys_text_draw_string

    ld hl, #reward_s_gold
    ld de, #reward_buf
    call sys_text_str_copy
    ld hl, (reward_gold_awarded)
    call gc_word2asc
    xor a
    ld (de), a
    ld b, #REWARD_GOLD_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_buf
    ld c, #2                        ;; orange, matches the combat energy line
    call sys_text_draw_string

    ld a, (reward_card_ids)
    ld b, #REWARD_CARD_Y
    ld c, #REWARD_CARD_X0
    call grd_draw_card
    ld a, (reward_card_ids+1)
    ld b, #REWARD_CARD_Y
    ld c, #(REWARD_CARD_X0+REWARD_CARD_SPACING)
    call grd_draw_card
    ld a, (reward_card_ids+2)
    ld b, #REWARD_CARD_Y
    ld c, #(REWARD_CARD_X0+REWARD_CARD_SPACING*2)
    call grd_draw_card

    ld b, #(REWARD_CARD_Y+(S_CARDS_HEIGHT-9)/2)  ;; "SKIP" — 4th selectable
    ld c, #(REWARD_CARD_X0+REWARD_CARD_SPACING*3) ;; option, text only, no
    ld de, #0xC000                                ;; card sprite, same
    call cpct_getScreenPtr_asm                    ;; spacing as the cards
    ex de, hl
    ld hl, #reward_s_skip
    ld c, #0
    call sys_text_draw_string

    ld b, #REWARD_HINT_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_s_hint
    ld c, #0
    call sys_text_draw_string

    call game_reward_draw_selection
    jp game_reward_draw_desc

;;-----------------------------------------------------------------
;; grd_draw_card (internal)
;;   Input: A = card id, B = y (px), C = x (bytes). Modified: AF, BC, DE, HL
grd_draw_card:
    ld (grd_card_id), a
    push af
    ld a, c
    ld (grd_card_x), a
    pop af
    push af
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop af
    call gc_draw_card                  ;; combat.s — single draw path for card
                                        ;; art, handles the upgrade overlay too

    ;; cost badge, top-left corner — same small-digit yellow convention as
    ;; the hand's own cards (combat.s's gc_draw_hand_card_y)
    ld a, (grd_card_id)
    and #CARD_ID_MASK                  ;; strip CARD_UPGRADED_BIT before indexing
    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (reward_cost_digit), a
    ld a, (grd_card_x)
    ld c, a
    ld b, #(REWARD_CARD_Y+2)
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (reward_cost_digit)
    ld b, #5                        ;; pen 5 = Orange (PALETTE0)
    jp sys_text_draw_small_char_number

;;-----------------------------------------------------------------
;;
;; game_reward_draw_selection
;;
;;  Redraws the down-pointing arrow (_s_arrow) above whichever of the 3
;;  cards reward_sel currently points at — erases the whole row above the
;;  cards first so moving the selection doesn't leave the old arrow behind.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_reward_draw_selection::
    ld b, #REWARD_ARROW_Y
    ld c, #REWARD_CARD_X0
    ld d, #S_ARROW_HEIGHT
    ld e, #(REWARD_CARD_SPACING*3+S_ARROW_WIDTH)  ;; spans X0 to past the
    call gc_erase_row               ;; SKIP option — gc_erase_row auto-
                                     ;; chunks, no 64-byte cap worry here

    ld a, (reward_sel)
    ld h, #REWARD_CARD_SPACING
    ld e, a
    call sys_util_h_times_e         ;; l = sel * spacing — uniform for all
    ld a, l                         ;; 4 options now, no special case
    add a, #REWARD_CARD_X0
    ld c, a
    ld b, #REWARD_ARROW_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;;
;; game_reward_draw_desc
;;
;;  Shows the selected card's description (gc_card_desc, combat.s) below
;;  the card row.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_reward_draw_desc::
    ld b, #REWARD_DESC_Y
    ld c, #0
    ld d, #9
    ld e, #80
    call gc_erase_row               ;; erase the previous description first
                                     ;; (chunks into <=32-byte pieces —
                                     ;; cpct_drawSolidBox_asm's own width
                                     ;; cap is 64, see combat.s's gotcha)

    ld a, (reward_sel)
    cp #3
    jr nz, grdd_card
    ld hl, #reward_s_skip_desc
    ld (reward_desc_ptr), hl
    jr grdd_have_ptr
grdd_card:
    ld hl, #reward_card_ids
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; a = card id
    and #CARD_ID_MASK                ;; strip CARD_UPGRADED_BIT before indexing
    add a, a                        ;; *2, word table
    ld hl, #gc_card_desc
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (reward_desc_ptr), a
    inc hl
    ld a, (hl)
    ld (reward_desc_ptr+1), a
grdd_have_ptr:

    ;; SKIP has no card name to colour — draw its text plain white and stop
    ld a, (reward_sel)
    cp #3
    jr nz, grdd_split
    ld b, #REWARD_DESC_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (reward_desc_ptr)
    ld c, #0
    jp sys_text_draw_string

    ;; Split at the colon: name (+colon) in Sky Blue, effect text after it
    ;; in white — two separate draws from the start (per user direction:
    ;; not a white pass then a colour overdraw), matching combat.s's card
    ;; description.
grdd_split:
    ld hl, (reward_desc_ptr)
    ld de, #grdd_name_buf
    ld b, #0                        ;; b = name length incl. colon (chars)
grdd_copy_name:
    ld a, (hl)
    ld (de), a
    inc hl
    inc de
    inc b
    or a
    jr z, grdd_name_copied          ;; shouldn't happen — every card desc
                                     ;; has a colon — but don't run off the end
    cp #58                          ;; ':'
    jr nz, grdd_copy_name
    xor a
    ld (de), a                      ;; NUL-terminate right after the colon
grdd_name_copied:
    ld (grdd_rest_ptr), hl
    ld a, b
    ld (grdd_name_len), a

    ld b, #REWARD_DESC_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #grdd_name_buf
    ld c, #9                        ;; colour index 9 = Sky Blue (sys/text.s)
    call sys_text_draw_string

    ld a, (grdd_name_len)
    add a, a                        ;; *FONT_WIDTH (2 bytes/char)
    add a, #2
    ld c, a
    ld b, #REWARD_DESC_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (grdd_rest_ptr)
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;;
;; game_reward_update
;;
;;  Called every frame while _app_state==2 (app.s). Left/Right move the
;;  selection across all 4 options (3 cards + SKIP), Space confirms
;;  whatever's selected (adds the card via game_run_add_card, or does
;;  nothing if SKIP), Esc is also still bound straight to skip as a
;;  shortcut — either way, resolves back to the map (full redraw, matching
;;  what app.s's old win-path did directly). Debounced (reward_input_
;;  locked) — this loop is called every frame with no vsync-throttling of
;;  its own, so an unguarded key check fires many times per human
;;  keypress (user-reported: the arrow jumped 2 steps on one tap).
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_reward_update::
    ld a, (reward_input_locked)
    or a
    jr z, gru_dispatch
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (reward_input_locked), a
    ret

gru_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, gru_right
    ld a, (reward_sel)
    or a
    jr z, gru_moved                 ;; already at 0, no wrap
    dec a
    ld (reward_sel), a
    jr gru_redraw_sel
gru_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, gru_space
    ld a, (reward_sel)
    cp #3
    jr z, gru_moved                 ;; already at 3 (SKIP), no wrap
    inc a
    ld (reward_sel), a
gru_redraw_sel:
    call game_reward_draw_selection
    call game_reward_draw_desc
gru_moved:
    ld a, #1
    ld (reward_input_locked), a     ;; Left/Right fired (or hit an edge) —
    ret                              ;; lock until released, see the debounce
                                     ;; check at the top of this function

gru_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    jr z, gru_esc
    ld a, (reward_sel)
    cp #3
    jr z, gru_resolve                ;; SKIP selected: take nothing
    ld hl, #reward_card_ids
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    call game_run_add_card
    jp gru_resolve

gru_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z                            ;; nothing pressed: wait

gru_resolve:
    xor a
    ld (_app_state), a
    call sys_render_clear_front_buffer
    jp game_map_render_all
