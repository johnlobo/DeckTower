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

.module game_event

.include "cpctelera.h.s"
.include "game/event.h.s"
.include "game/combat.h.s"      ;; S_ARROW_WIDTH/HEIGHT, pc_state/pc_life/pc_max_life
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

event_state::        .db 0
event_id:             .db 0     ;; EVENT_CHEST_TRAP or EVENT_FORGOTTEN_SHRINE
event_sel:            .db 0     ;; selected option, 0/1
event_input_locked:   .db 0
event_msg_ptr:        .dw 0
event_buf: .ds 20
event_opta_x:          .db 0   ;; x (bytes) options are actually drawn at —
event_optb_x:          .db 0   ;; computed per event_id, see event_calc_option_x
event_tmp_wa:           .db 0
event_tmp_wb:           .db 0
event_tmp_ptr:          .dw 0

event_s_title_chest:  .asciz "TRAPPED CHEST"
event_s_desc_chest:   .asciz "A CHEST TOO EASY TO FIND."
event_s_opt_open:     .asciz "OPEN IT"
event_s_opt_leave:    .asciz "LEAVE"

event_s_title_shrine: .asciz "FORGOTTEN SHRINE"
event_s_desc_shrine:  .asciz "A SILENT SHRINE INVITES REFLECTION."
event_s_opt_pray:     .asciz "PRAY"
event_s_opt_steal:    .asciz "STEAL OFFERINGS"

event_s_found_prefix: .asciz "FOUND "
event_s_gold_suffix:  .asciz " GOLD"
event_s_lost_life:    .asciz "LOST 8 LIFE"
event_s_untouched:    .asciz "YOU LEAVE UNTOUCHED"
event_s_healed_full:  .asciz "HEALED TO FULL"
event_s_stole_gold:   .asciz "STOLE 30 GOLD"
event_s_press_key:    .asciz "PRESS ANY KEY"
event_s_hint:         .asciz "SPACE: CONFIRM"

;; per-event string tables, indexed by event_id
event_title_table: .dw event_s_title_chest, event_s_title_shrine
event_desc_table:  .dw event_s_desc_chest,  event_s_desc_shrine
event_opta_table:  .dw event_s_opt_open,    event_s_opt_pray
event_optb_table:  .dw event_s_opt_leave,   event_s_opt_steal

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_event_start
;;
;;  Entry point for NODE_EVENT — app.s's gau_map routes here directly, same
;;  as NODE_REST. Picks one of EVENT_COUNT events uniformly at random and
;;  draws EVENT_STATE_CHOICE. Sets _app_state=5; app.s dispatches to
;;  game_event_update from there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_event_start::
    ld a, #(EVENT_COUNT-1)
    call sys_util_get_random_number
    ld (event_id), a

    ld a, #EVENT_STATE_CHOICE
    ld (event_state), a
    xor a
    ld (event_sel), a
    ld (event_input_locked), a
    ld a, #5
    ld (_app_state), a

    call sys_render_clear_front_buffer
    call game_combat_draw_topbar
    jp event_draw_choice

;;-----------------------------------------------------------------
;; event_table_lookup (internal)
;;   Input: HL = table base (one of the *_table arrays above)
;;   Output: HL = table[event_id] (a string pointer)
;;   Modified: AF, DE, HL
event_table_lookup:
    ld a, (event_id)
    add a, a                        ;; *2, each entry is a word
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ret

;;-----------------------------------------------------------------
;; event_str_width (internal)
;;   Input: HL = asciz string pointer
;;   Output: A = width in bytes (length*2 — mode 0, FONT_WIDTH=2 bytes/char,
;;           same convention as node_placeholder.s's title centring)
;;   Modified: AF
event_str_width:
    call sys_text_str_length
    add a, a
    ret

;;-----------------------------------------------------------------
;; event_calc_option_x (internal)
;;   Computes event_opta_x/event_optb_x so the two current-event option
;;   strings, placed EVENT_OPTION_GAP bytes apart, are centred as a pair on
;;   the 80-byte-wide screen.
;;   Modified: AF, BC, DE, HL
event_calc_option_x:
    ld hl, #event_opta_table
    call event_table_lookup
    call event_str_width
    ld (event_tmp_wa), a

    ld hl, #event_optb_table
    call event_table_lookup
    call event_str_width
    ld (event_tmp_wb), a

    ld a, (event_tmp_wa)
    ld b, a
    ld a, (event_tmp_wb)
    add a, b
    add a, #EVENT_OPTION_GAP        ;; a = total width of the pair
    ld b, a
    ld a, #80
    sub b
    srl a                            ;; a = startX, centred
    ld (event_opta_x), a

    ld b, a
    ld a, (event_tmp_wa)
    add a, b
    add a, #EVENT_OPTION_GAP
    ld (event_optb_x), a
    ret

;;-----------------------------------------------------------------
;; event_draw_choice (internal)
;;   Redraws the EVENT_STATE_CHOICE screen: title (centred, Sky Blue),
;;   description, the two options (centred as a pair, arrow above
;;   whichever event_sel points at), and the hint.
;;   Modified: AF, BC, DE, HL
event_draw_choice:
    call event_calc_option_x

    ld hl, #event_title_table
    call event_table_lookup
    ld (event_tmp_ptr), hl
    call event_str_width
    ld b, a
    ld a, #80
    sub b
    srl a                            ;; a = centred x for the title
    ld c, a
    ld b, #EVENT_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (event_tmp_ptr)
    ld c, #EVENT_TITLE_PEN
    call sys_text_draw_string

    ld hl, #event_desc_table
    call event_table_lookup
    ex de, hl
    ld b, #EVENT_DESC_Y
    ld c, #2
    push de
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop hl
    ld c, #0
    call sys_text_draw_string

    ld hl, #event_opta_table
    call event_table_lookup
    ex de, hl
    ld a, (event_opta_x)
    ld c, a
    ld b, #EVENT_OPTION_Y
    push de
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop hl
    ld c, #0
    call sys_text_draw_string

    ld hl, #event_optb_table
    call event_table_lookup
    ex de, hl
    ld a, (event_optb_x)
    ld c, a
    ld b, #EVENT_OPTION_Y
    push de
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop hl
    ld c, #0
    call sys_text_draw_string

    ld b, #EVENT_HINT_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #event_s_hint
    ld c, #0
    call sys_text_draw_string

    jp event_draw_selection_arrow

;;-----------------------------------------------------------------
;; event_draw_selection_arrow (internal)
;;   Redraws the down-pointing arrow (_s_arrow) above whichever option
;;   event_sel points at, using event_opta_x/event_optb_x (computed by
;;   event_calc_option_x — the pair's x positions vary per event, unlike
;;   rest.s/reward.s's fixed-spacing options). Erases the whole row first
;;   since the previous position may be anywhere across the screen.
;;   Modified: AF, BC, DE, HL
event_draw_selection_arrow:
    ld b, #EVENT_ARROW_Y
    ld c, #0
    ld d, #S_ARROW_HEIGHT
    ld e, #80
    call gc_erase_row

    ld a, (event_sel)
    or a
    jr z, edsa_x_set
    ld a, (event_optb_x)
    jr edsa_have_x
edsa_x_set:
    ld a, (event_opta_x)
edsa_have_x:
    ld c, a
    ld b, #EVENT_ARROW_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; event_draw_result (internal)
;;   Shows event_msg_ptr plus a generic "press any key" line.
;;   Modified: AF, BC, DE, HL
event_draw_result:
    call sys_render_clear_front_buffer
    call game_combat_draw_topbar
    ld b, #EVENT_RESULT_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (event_msg_ptr)
    ld c, #0
    call sys_text_draw_string

    ld b, #(EVENT_RESULT_Y+18)
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #event_s_press_key
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; event_apply_chest (internal)
;;   EVENT_CHEST_TRAP: event_sel=0 (OPEN IT) is 50/50 gold gain (20-30) or
;;   an 8-life loss (clamped to a minimum of 1 — see event.h.s's comment on
;;   why); event_sel=1 (LEAVE) does nothing. Builds event_msg_ptr.
;;   Modified: AF, BC, DE, HL
event_apply_chest:
    ld a, (event_sel)
    or a
    jr nz, eac_leave

    ld a, #1
    call sys_util_get_random_number  ;; 0 or 1, 50/50
    or a
    jr nz, eac_life_loss

    ld a, #(EVENT_CHEST_GOLD_MIN-1)  ;; 0..9
    call sys_util_get_random_number
    add a, #EVENT_CHEST_GOLD_MIN     ;; 20..29 (design: "20-30", off-by-one
                                      ;; not worth a wider random range here)
    ld (event_buf+10), a             ;; stash the amount for game_run_add_gold
    ld l, a
    ld h, #0
    call game_run_add_gold

    ld hl, #event_s_found_prefix
    ld de, #event_buf
    call sys_text_str_copy
    ld a, (event_buf+10)
    call gc_num2asc
    ld hl, #event_s_gold_suffix
    call sys_text_str_copy
    xor a
    ld (de), a
    ld hl, #event_buf
    ld (event_msg_ptr), hl
    ret
eac_life_loss:
    ld a, (pc_state+pc_life)
    cp #9
    jr c, eac_clamp
    sub #EVENT_CHEST_LIFE_LOSS
    jr eac_life_set
eac_clamp:
    ld a, #1
eac_life_set:
    ld (pc_state+pc_life), a
    ld hl, #event_s_lost_life
    ld (event_msg_ptr), hl
    ret
eac_leave:
    ld hl, #event_s_untouched
    ld (event_msg_ptr), hl
    ret

;;-----------------------------------------------------------------
;; event_apply_shrine (internal)
;;   EVENT_FORGOTTEN_SHRINE: event_sel=0 (PRAY) heals to full life;
;;   event_sel=1 (STEAL OFFERINGS) adds 30 gold. Builds event_msg_ptr.
;;   Modified: AF, BC, DE, HL
event_apply_shrine:
    ld a, (event_sel)
    or a
    jr nz, eas_steal

    ld a, (pc_state+pc_max_life)
    ld (pc_state+pc_life), a
    ld hl, #event_s_healed_full
    ld (event_msg_ptr), hl
    ret
eas_steal:
    ld hl, #EVENT_SHRINE_STEAL_GOLD
    call game_run_add_gold
    ld hl, #event_s_stole_gold
    ld (event_msg_ptr), hl
    ret

;;-----------------------------------------------------------------
;;
;; game_event_update
;;
;;  Called every frame while _app_state==5 (app.s). Dispatches on
;;  event_state to the matching sub-screen's input handler.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_event_update::
    ld a, (event_state)
    cp #EVENT_STATE_CHOICE
    jp z, event_update_choice
    jp event_update_waitkey         ;; RESULT

;;-----------------------------------------------------------------
;; event_update_choice (internal)
;;   Left/Right toggles event_sel between the two options, Space confirms
;;   and applies the event's effect. Debounced (event_input_locked), same
;;   pattern as rest.s.
event_update_choice:
    ld a, (event_input_locked)
    or a
    jr z, euc_dispatch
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
    xor a
    ld (event_input_locked), a
    ret
euc_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, euc_right
    ld a, (event_sel)
    or a
    jr z, euc_locked
    dec a
    ld (event_sel), a
    call event_draw_selection_arrow
    jr euc_locked
euc_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, euc_space
    ld a, (event_sel)
    cp #1
    jr z, euc_locked
    inc a
    ld (event_sel), a
    call event_draw_selection_arrow
euc_locked:
    ld a, #1
    ld (event_input_locked), a
    ret
euc_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (event_input_locked), a

    ld a, (event_id)
    cp #EVENT_CHEST_TRAP
    jr nz, euc_shrine
    call event_apply_chest
    jr euc_result
euc_shrine:
    call event_apply_shrine
euc_result:
    ld a, #EVENT_STATE_RESULT
    ld (event_state), a
    jp event_draw_result

;;-----------------------------------------------------------------
;; event_update_waitkey (internal)
;;   EVENT_STATE_RESULT: any key -> map (node consumed, same convention as
;;   node_placeholder/rest).
event_update_waitkey:
    call cpct_isAnyKeyPressed_asm
    ret z
    ld a, #1
    ld (_app_space_locked), a

    call game_map_confirm_move
    call game_map_mark_visited
    xor a
    ld (_app_state), a
    call sys_render_clear_front_buffer
    jp game_map_render_all
