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

.module game_rest

.include "cpctelera.h.s"
.include "game/rest.h.s"
.include "game/combat.h.s"      ;; S_CARDS_WIDTH/HEIGHT, pc_state/pc_life/pc_max_life
.include "game/cards_data.h.s"  ;; CARD_UPGRADED_BIT/CARD_ID_MASK
.include "game/run.h.s"         ;; RUN_DECK_MAX
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

rest_state::         .db 0
rest_sel:            .db 0     ;; REST_STATE_CHOICE: 0=HEAL, 1=UPGRADE CARD
rest_input_locked:   .db 0

rest_pick_list:      .ds RUN_DECK_MAX  ;; run_deck INDICES not yet upgraded
rest_pick_count:     .db 0
rest_pick_cursor:    .db 0
rest_pick_deck_idx:  .db 0            ;; run_deck index chosen, valid from
                                        ;; REST_STATE_CONFIRM onward
rest_confirm_card_id: .db 0
rest_pick_grid_i:    .db 0            ;; grid-draw loop counter (rest_draw_picker)
rest_pick_tmp_x:     .db 0
rest_pick_tmp_y:     .db 0
rest_pick_page:       .db 0           ;; currently-displayed page (cursor/REST_PICK_PAGE_SIZE)
rest_pick_page_start: .db 0           ;; page * REST_PICK_PAGE_SIZE
rest_pick_total_pages: .db 0
rest_pick_box_pattern: .db 0
rest_pick_box_x:      .db 0          ;; last position rest_pick_draw_box XOR-
rest_pick_box_y:      .db 0          ;; drew the selector box at
rest_pick_box_valid:  .db 0          ;; 1 if a box is currently on screen
                                        ;; (rest_pick_erase_box is a no-op
                                        ;; otherwise)
rest_pick_old_page:   .db 0          ;; scratch for rest_pick_move_cursor
rest_pick_cursor_local: .db 0          ;; rest_pick_cursor - rest_pick_page_start
rest_pick_card_id:      .db 0          ;; stashed across gc_draw_card, needed
                                        ;; again after it returns for the cost badge
rest_pick_cost_upgraded: .db 0
rest_pick_cost_digit:    .db 0
rest_heal_amount:    .db 0
rest_life_before:    .db 0
rest_msg_ptr:        .dw 0
rest_result_x:       .db 0   ;; rest_draw_result scratch: centred x + text
rest_result_w:       .db 0   ;; width (bytes) of whichever line was just
                              ;; drawn, so the heart icon after it can be
                              ;; positioned without re-measuring

rest_s_title:   .asciz "REST SITE"
rest_s_heal:    .asciz "HEAL"
rest_s_upgrade: .asciz "UPGRADE CARD"
rest_s_hint_choice:  .asciz "SPACE: CONFIRM"
rest_s_hint_picker:  .asciz "SPACE: CHOOSE  ESC: BACK"
rest_s_hint_confirm: .asciz "SPACE: CONFIRM  ESC: BACK"
rest_s_press_key:    .asciz "PRESS ANY KEY"
rest_s_notice_full:  .asciz "DECK FULLY UPGRADED"
rest_s_upgraded:     .asciz "CARD UPGRADED!"
rest_s_life_prefix:  .asciz "LIFE: "
rest_s_life_slash:   .asciz "/"
rest_s_life_arrow:   .asciz " -> "
rest_s_normal_label:   .asciz "NORMAL"
rest_s_upgraded_label: .asciz "UPGRADED"
rest_s_page_prefix:    .asciz "PAGE "
rest_s_page_slash:     .asciz "/"
rest_buf: .ds 20

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_rest_start
;;
;;  Entry point for NODE_REST — app.s's gau_map routes here directly
;;  (unlike MARKET/EVENT/CHEST, which still go through game/node_
;;  placeholder.s). Sets _app_state=4; app.s dispatches to
;;  game_rest_update from there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_rest_start::
    ld a, #REST_STATE_CHOICE
    ld (rest_state), a
    xor a
    ld (rest_sel), a
    ld (rest_input_locked), a
    ld a, #4
    ld (_app_state), a

    call game_draw_generic_background
    call game_combat_draw_topbar     ;; gold/level/step/deck — reused outside
                                      ;; combat, same as node_placeholder.s
    jp rest_draw_choice

;;-----------------------------------------------------------------
;; rest_draw_choice (internal)
;;   Redraws the REST_STATE_CHOICE screen: title, the two options (">"
;;   prefix on whichever rest_sel points at), and the hint line.
;;   Modified: AF, BC, DE, HL
rest_draw_choice:
    call game_draw_band_background   ;; same decorative strip as the market
                                      ;; screen, per user direction — sits
                                      ;; right above REST_HINT_Y with zero
                                      ;; gap (see its own comment)
    call rest_draw_life

    ld hl, #rest_s_title
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #REST_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_title
    ld c, #10         ;; sys/text.s swap-colour index 10 = Sky Blue (NOT a
                       ;; raw PALETTE0 pen — see market.h.s's MARKET_TITLE_PEN)
    call sys_text_draw_string

    ld hl, #rest_s_heal
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #REST_OPTION_COL_W
    sub b
    srl a
    add a, #REST_OPTION_COL0_X
    ld c, a
    ld b, #REST_OPTION_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_heal
    ld c, #0
    call sys_text_draw_string

    ld hl, #rest_s_upgrade
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #REST_OPTION_COL_W
    sub b
    srl a
    add a, #REST_OPTION_COL1_X
    ld c, a
    ld b, #REST_OPTION_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_upgrade
    ld c, #0
    call sys_text_draw_string

    ;; Unpack both rest icons into _scratch_buf: frame 0 at +0,
    ;; frame 1 at + one frame's byte size. See src/sys/compression.h.s.
    ld hl, #_rest_pack_end
    ld de, #(S_REST_WIDTH * S_REST_HEIGHT * 2)
    call sys_compression_unpack

    ld b, #REST_OPTION_IMG_Y
    ld c, #REST_OPTION_IMG_X0
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_scratch_buf                                    ;; frame 0
    ld c, #S_REST_WIDTH
    ld b, #S_REST_HEIGHT
    call cpct_drawSprite_asm

    ld b, #REST_OPTION_IMG_Y
    ld c, #REST_OPTION_IMG_X1
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_scratch_buf + (S_REST_WIDTH * S_REST_HEIGHT)   ;; frame 1
    ld c, #S_REST_WIDTH
    ld b, #S_REST_HEIGHT
    call cpct_drawSprite_asm

    ld b, #REST_HINT_Y
    ld c, #REST_HINT_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_hint_choice
    ld c, #0
    call sys_text_draw_string

    jp rest_draw_selection_arrow

;;-----------------------------------------------------------------
;; rest_draw_selection_arrow (internal)
;;   Redraws the down-pointing arrow (_s_arrow) above whichever option
;;   rest_sel points at — erases the row above both options first, same
;;   pattern as reward.s's game_reward_draw_selection.
;;   Modified: AF, BC, DE, HL
rest_draw_selection_arrow:
    ld b, #REST_ARROW_Y
    ld c, #REST_ARROW_ERASE_X
    ld d, #S_ARROW_HEIGHT
    ld e, #REST_ARROW_ERASE_W
    call gc_erase_row

    ld a, (rest_sel)
    or a
    ld a, #REST_OPTION_ARROW_X0
    jr z, rdsa_x_ready
    ld a, #REST_OPTION_ARROW_X1
rdsa_x_ready:
    ld c, a
    ld b, #REST_ARROW_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; rest_build_life_str (internal)
;;   Fills rest_buf with "LIFE: n/max", NUL-terminated — factored out of
;;   rest_draw_life so rest_draw_result can draw the same string at its
;;   own x (left-aligned, not centred under the HEAL icon column) with a
;;   heart icon after it.
;;   Modified: AF, DE, HL
rest_build_life_str:
    ld hl, #rest_s_life_prefix
    ld de, #rest_buf
    call sys_text_str_copy
    ld a, (pc_state+pc_life)
    call gc_num2asc
    ld hl, #rest_s_life_slash
    call sys_text_str_copy
    ld a, (pc_state+pc_max_life)
    call gc_num2asc
    xor a
    ld (de), a
    ret

;;-----------------------------------------------------------------
;; rest_draw_life (internal)
;;   Draws "LIFE: n/max" at REST_LIFE_Y, centred under the HEAL (life
;;   recovery) icon column — the topbar itself only shows gold/level/
;;   step/deck (game_combat_draw_topbar), so this is the only place any
;;   rest sub-screen shows the player's current life.
;;   Modified: AF, BC, DE, HL
rest_draw_life:
    call rest_build_life_str
    ld hl, #rest_buf
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #REST_OPTION_COL_W
    sub b
    srl a
    add a, #REST_OPTION_COL0_X
    ld c, a
    ld b, #REST_LIFE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_buf
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; rest_draw_heart_icon (internal)
;;   Draws the topbar's heart icon (topbar_icons.png frame 0) at an
;;   arbitrary position — used by rest_draw_result to cap off the message
;;   and life strings, per user direction.
;;   Input: B=y, C=x
;;   Modified: AF, BC, DE, HL
rest_draw_heart_icon:
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #(_s_topbar_icons_0+TOPBAR_ICON_LIFE*S_TOPBAR_ICONS_WIDTH*S_TOPBAR_ICONS_HEIGHT)
    ld c, #S_TOPBAR_ICONS_WIDTH
    ld b, #S_TOPBAR_ICONS_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; rest_build_pick_list (internal)
;;   Fills rest_pick_list with every run_deck INDEX whose card does NOT
;;   carry CARD_UPGRADED_BIT; rest_pick_count = how many.
;;   Modified: AF, BC, DE, HL
rest_build_pick_list:
    xor a
    ld (rest_pick_count), a
    ld b, a                          ;; b = index into run_deck
    ld hl, #run_deck
rbpl_loop:
    ld a, (run_deck_count)
    cp b
    jr z, rbpl_done
    ld a, (hl)
    and #CARD_UPGRADED_BIT
    jr nz, rbpl_skip
    push hl
    push bc
    ld a, (rest_pick_count)
    ld e, a
    ld d, #0
    ld hl, #rest_pick_list
    add hl, de
    ld a, b
    ld (hl), a
    ld a, (rest_pick_count)
    inc a
    ld (rest_pick_count), a
    pop bc
    pop hl
rbpl_skip:
    inc hl
    inc b
    jr rbpl_loop
rbpl_done:
    ret

;;-----------------------------------------------------------------
;; rest_calc_page (internal)
;;   Splits rest_pick_cursor into rest_pick_page / rest_pick_page_start
;;   (page*REST_PICK_PAGE_SIZE) / rest_pick_cursor_local (cursor's index
;;   within that page, 0..REST_PICK_PAGE_SIZE-1), and recomputes
;;   rest_pick_total_pages from rest_pick_count (cheap, always called
;;   from rest_draw_picker anyway).
;;   Modified: AF, BC, DE, HL
rest_calc_page:
    ld a, (rest_pick_cursor)
    ld b, #0
rcp_loop:
    cp #REST_PICK_PAGE_SIZE
    jr c, rcp_done
    sub #REST_PICK_PAGE_SIZE
    inc b
    jr rcp_loop
rcp_done:
    ld (rest_pick_cursor_local), a
    ld a, b
    ld (rest_pick_page), a
    ld h, #REST_PICK_PAGE_SIZE
    ld e, a
    call sys_util_h_times_e         ;; l = page*page_size
    ld a, l
    ld (rest_pick_page_start), a

    ld a, (rest_pick_count)
    ld b, #0
rcp_tp_loop:
    cp #REST_PICK_PAGE_SIZE
    jr c, rcp_tp_check
    sub #REST_PICK_PAGE_SIZE
    inc b
    jr rcp_tp_loop
rcp_tp_check:
    or a
    jr z, rcp_tp_store          ;; exact multiple: no partial page to add
    inc b
rcp_tp_store:
    ld a, b
    ld (rest_pick_total_pages), a
    ret

;;-----------------------------------------------------------------
;; rest_pick_row_col (internal)
;;   Input: A = index within a page (0..REST_PICK_PAGE_SIZE-1)
;;   Output: B = row, C = col (REST_PICK_COLS per row)
;;   Modified: AF, BC
rest_pick_row_col:
    ld b, #0
rprc_loop:
    cp #REST_PICK_COLS
    jr c, rprc_done
    sub #REST_PICK_COLS
    inc b
    jr rprc_loop
rprc_done:
    ld c, a
    ret

;;-----------------------------------------------------------------
;; rest_draw_page_label (internal)
;;   Draws "PAGE n/m" (1-based) at REST_PICK_PAGE_LABEL_X/Y. Only called
;;   when rest_pick_total_pages>1.
;;   Modified: AF, BC, DE, HL
rest_draw_page_label:
    ld hl, #rest_s_page_prefix
    ld de, #rest_buf
    call sys_text_str_copy
    ld a, (rest_pick_page)
    inc a                            ;; display 1-based
    call gc_num2asc
    ld hl, #rest_s_page_slash
    call sys_text_str_copy
    ld a, (rest_pick_total_pages)
    call gc_num2asc
    xor a
    ld (de), a
    ld b, #REST_PICK_PAGE_LABEL_Y
    ld c, #REST_PICK_PAGE_LABEL_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_buf
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; rest_draw_picker (internal)
;;   Full redraw of the current picker page: recomputes the page from
;;   rest_pick_cursor (rest_calc_page), erases the grid area, draws every
;;   card on that page, the yellow selector box (sys_render_pen_solid_
;;   byte + sys_render_draw_box, same convention as game/map.s's node
;;   selector) over the cursor's card, that card's description, the
;;   hint, and (if there's more than one page) a "PAGE n/m" label.
;;   Called on entry and on every Left/Right move — redoing the whole
;;   page is simpler than an incremental cursor-only redraw and cheap
;;   enough at <=REST_PICK_PAGE_SIZE cards.
;;   Modified: AF, BC, DE, HL
rest_draw_picker:
    call rest_calc_page

    ;; Erase the WHOLE grid block in one contiguous sweep (top of row 0's
    ;; box down to bottom of the last row's box) rather than one call per
    ;; row -- REST_PICK_ROW_SPACING is only 2px taller than a boxed card
    ;; (S_CARDS_HEIGHT+REST_PICK_BOX_HPAD), so per-row erase blocks left a
    ;; thin uncovered gap between rows where a border line could survive
    ;; a redraw (real bug, user-reported: box left a stray line behind
    ;; when moving).
    ld b, #(REST_PICK_CARD_Y0-(REST_PICK_BOX_HPAD/2))
    ld c, #0
    ld d, #(REST_PICK_ROW_SPACING*(REST_PICK_ROWS_MAX-1)+S_CARDS_HEIGHT+REST_PICK_BOX_HPAD)
    ld e, #80
    call gc_erase_row

    xor a
    ld (rest_pick_grid_i), a
rdp_grid_loop:
    ld a, (rest_pick_page_start)
    ld b, a
    ld a, (rest_pick_grid_i)
    cp #REST_PICK_PAGE_SIZE
    jp nc, rdp_grid_done
    add a, b                        ;; a = absolute index into rest_pick_list
    ld hl, #rest_pick_count
    cp (hl)
    jp nc, rdp_grid_done            ;; abs_index >= count: past the last card

    push af                         ;; stash absolute index
    ld a, (rest_pick_grid_i)
    call rest_pick_row_col          ;; local index -> b=row,c=col
    push bc
    ld a, c
    ld h, #REST_PICK_COL_SPACING
    ld e, a
    call sys_util_h_times_e         ;; l = col*spacing
    ld a, l
    add a, #REST_PICK_X0
    ld (rest_pick_tmp_x), a
    pop bc
    push bc
    ld a, b
    ld h, #REST_PICK_ROW_SPACING
    ld e, a
    call sys_util_h_times_e         ;; l = row*spacing
    ld a, l
    add a, #REST_PICK_CARD_Y0
    ld (rest_pick_tmp_y), a
    pop bc

    pop af                          ;; absolute index back
    ld hl, #rest_pick_list
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; run_deck index
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; card id (raw, may carry the bit —
                                     ;; none in this list do, by construction)
    ld (rest_pick_card_id), a

    push af
    ld a, (rest_pick_tmp_y)
    ld b, a
    ld a, (rest_pick_tmp_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop af
    call gc_draw_card

    ;; cost badge, top-left corner — same convention as combat.s's
    ;; gc_draw_hand_card_y / reward.s's grd_draw_card (was missing here:
    ;; the picker only ever called gc_draw_card, which draws art only).
    ld a, (rest_pick_card_id)
    and #CARD_UPGRADED_BIT
    ld (rest_pick_cost_upgraded), a
    ld a, (rest_pick_card_id)
    and #CARD_ID_MASK
    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (rest_pick_cost_digit), a
    ld a, (rest_pick_tmp_x)
    ld c, a
    ld a, (rest_pick_tmp_y)
    inc a
    inc a                            ;; 2px lower, matches combat.s/reward.s
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl                        ;; DE = dst -- keep intact, see combat.s's
                                      ;; gc_draw_hand_card_y comment (D/DE must
                                      ;; survive to sys_text_draw_small_char_number)
    ld b, #15                        ;; pen 15 = Bright White (PALETTE0)
    ld a, (rest_pick_cost_upgraded)
    or a
    jr z, rdp_cost_color_set
    ld b, #8                         ;; upgraded cards: Bright Yellow (pen 8)
rdp_cost_color_set:
    ld a, (rest_pick_cost_digit)
    call sys_text_draw_small_char_number

    ld a, (rest_pick_grid_i)
    inc a
    ld (rest_pick_grid_i), a
    jp rdp_grid_loop
rdp_grid_done:

    ld b, #REST_PICK_PAGE_LABEL_Y
    ld c, #REST_PICK_PAGE_LABEL_X
    ld d, #9
    ld e, #24
    call gc_erase_row
    ld a, (rest_pick_total_pages)
    cp #1
    jr z, rdp_no_label
    call rest_draw_page_label
rdp_no_label:

    xor a
    ld (rest_pick_box_valid), a     ;; grid was just redrawn from scratch --
                                     ;; no old box on screen to erase first
    call rest_pick_draw_box
    call rest_pick_draw_desc

    ld b, #REST_PICK_HINT_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_hint_picker
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; rest_pick_draw_box (internal)
;;   XOR-draws the selector box at rest_pick_cursor_local's grid cell
;;   (sys_render_draw_box_xor -- toggles the border pixels rather than
;;   overwriting them, so the same call both draws and erases) and stashes
;;   its position in rest_pick_box_x/y so rest_pick_erase_box can undo it
;;   later without needing to redraw the card underneath.
;;   Modified: AF, BC, DE, HL
rest_pick_draw_box:
    ld h, #8                        ;; pen 8 = firmware colour 24, bright
    ld l, #8                        ;; yellow -- same as game/map.s's node
    call sys_render_pen_solid_byte  ;; selector box
    ld a, l
    ld (rest_pick_box_pattern), a

    ld a, (rest_pick_cursor_local)
    call rest_pick_row_col          ;; b=row,c=col of the cursor's cell
    push bc
    ld a, c
    ld h, #REST_PICK_COL_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #REST_PICK_X0
    sub #(REST_PICK_BOX_WPAD/2)
    ld (rest_pick_tmp_x), a
    ld (rest_pick_box_x), a
    pop bc
    push bc
    ld a, b
    ld h, #REST_PICK_ROW_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #REST_PICK_CARD_Y0
    sub #(REST_PICK_BOX_HPAD/2)
    ld (rest_pick_tmp_y), a
    ld (rest_pick_box_y), a
    pop bc

    call rest_pick_xor_box_at_tmp
    ld a, #1
    ld (rest_pick_box_valid), a
    ret

;;-----------------------------------------------------------------
;; rest_pick_erase_box (internal)
;;   Undoes whatever rest_pick_draw_box last drew, by XOR-drawing the same
;;   pattern again at the position it stashed -- a no-op if no box is
;;   currently on screen (rest_pick_box_valid=0).
;;   Modified: AF, BC, DE, HL
rest_pick_erase_box:
    ld a, (rest_pick_box_valid)
    or a
    ret z
    ld a, (rest_pick_box_x)
    ld (rest_pick_tmp_x), a
    ld a, (rest_pick_box_y)
    ld (rest_pick_tmp_y), a
    jp rest_pick_xor_box_at_tmp

;;-----------------------------------------------------------------
;; rest_pick_xor_box_at_tmp (internal)
;;   Shared by rest_pick_draw_box/rest_pick_erase_box: XOR-draws the box
;;   (rest_pick_box_pattern) at rest_pick_tmp_x/y.
;;   Modified: AF, BC, DE, HL
rest_pick_xor_box_at_tmp:
    ld a, (rest_pick_tmp_y)
    ld b, a
    ld a, (rest_pick_tmp_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #(S_CARDS_HEIGHT+REST_PICK_BOX_HPAD-1)  ;; -1: top offset already
                                     ;; adds HPAD/2 above the card, so using
                                     ;; the full HPAD as height double-counts
                                     ;; the pad at the bottom (real bug,
                                     ;; user-reported: bottom border sat 1px
                                     ;; too low)
    ld c, #(S_CARDS_WIDTH+REST_PICK_BOX_WPAD)
    ld a, (rest_pick_box_pattern)
    jp sys_render_draw_box_xor

;;-----------------------------------------------------------------
;; rest_pick_draw_desc (internal)
;;   Erases and redraws just the description line for rest_pick_cursor's
;;   card -- split out of rest_draw_picker so the fast cursor-move path
;;   (rest_pick_move_cursor) can refresh it without touching the grid.
;;   Modified: AF, BC, DE, HL
rest_pick_draw_desc:
    ld b, #REST_PICK_DESC_Y
    ld c, #0
    ld d, #9
    ld e, #80
    call gc_erase_row

    ld a, (rest_pick_cursor)
    ld hl, #rest_pick_list
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; card id
    ld b, #REST_PICK_DESC_Y
    ld c, #2
    jp gc_draw_card_desc

;;-----------------------------------------------------------------
;; rest_pick_move_cursor (internal)
;;   Commits a new (already range-checked) cursor value and redraws just
;;   enough: if the move stays on the same page, only the selector box
;;   (XOR toggle, old position then new) and the description line move --
;;   the card grid itself is never repainted on a plain cursor move (user
;;   direction: repainting all the card art every keypress was wasteful
;;   and the box is cheap to move with XOR instead). Crossing a page
;;   boundary still needs the full rest_draw_picker regrid, since the
;;   cards actually shown are different.
;;   Input: A = new rest_pick_cursor value
;;   Modified: AF, BC, DE, HL
rest_pick_move_cursor:
    ld (rest_pick_cursor), a
    ld a, (rest_pick_page)
    ld (rest_pick_old_page), a
    call rest_calc_page             ;; recomputes page/page_start/cursor_local
                                     ;; /total_pages from the new cursor
    ld a, (rest_pick_page)
    ld hl, #rest_pick_old_page
    cp (hl)
    jr nz, rpmc_full_regrid
    call rest_pick_erase_box
    call rest_pick_draw_box
    jp rest_pick_draw_desc
rpmc_full_regrid:
    jp rest_draw_picker

;;-----------------------------------------------------------------
;; rest_draw_confirm (internal)
;;   Draws the same card twice (normal | upgraded, forcing CARD_UPGRADED_
;;   BIT off then on) side by side, with labels, plus the hint.
;;   Modified: AF, BC, DE, HL
rest_draw_confirm:
    call rest_draw_life
    ld a, (rest_pick_deck_idx)
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    and #CARD_ID_MASK
    ld (rest_confirm_card_id), a
    ld b, #REST_CARD_Y
    ld c, #REST_CONFIRM_X0
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (rest_confirm_card_id)
    call gc_draw_card
    ld a, #REST_CONFIRM_X0
    call rest_draw_confirm_cost

    ld a, (rest_confirm_card_id)
    or #CARD_UPGRADED_BIT
    ld (rest_confirm_card_id), a
    ld b, #REST_CARD_Y
    ld c, #REST_CONFIRM_X1
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (rest_confirm_card_id)
    call gc_draw_card
    ld a, #REST_CONFIRM_X1
    call rest_draw_confirm_cost

    ld b, #REST_CONFIRM_LABEL_Y
    ld c, #REST_CONFIRM_X0
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_normal_label
    ld c, #0
    call sys_text_draw_string

    ld b, #REST_CONFIRM_LABEL_Y
    ld c, #REST_CONFIRM_X1
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_upgraded_label
    ld c, #8                        ;; Bright Yellow, matches the upgrade overlay
    call sys_text_draw_string

    ;; Both descriptions, so the two versions can actually be compared —
    ;; the normal one first (card id without the bit, computed fresh since
    ;; rest_confirm_card_id currently holds the UPGRADED id from the draw
    ;; loop above), then the upgraded one already sitting in rest_confirm_
    ;; card_id.
    ld a, (rest_confirm_card_id)
    and #CARD_ID_MASK
    ld b, #REST_DESC_Y
    ld c, #2
    call gc_draw_card_desc

    ld a, (rest_confirm_card_id)     ;; still the upgraded id (bit 7 set)
    ld b, #REST_DESC_Y2
    ld c, #2
    call gc_draw_card_desc

    ld b, #REST_HINT_Y
    ld c, #REST_HINT_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_hint_confirm
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; rest_draw_confirm_cost (internal)
;;   Draws the cost badge for rest_confirm_card_id's CURRENT value (caller
;;   sets it right before calling: normal id, then upgraded id) at the
;;   given x (bytes, passed in A), REST_CARD_Y+2 -- same convention as
;;   combat.s's gc_draw_hand_card_y / reward.s's grd_draw_card.
;;   Input: A = x (bytes)
;;   Modified: AF, BC, DE, HL
rest_draw_confirm_cost:
    ld (rest_pick_tmp_x), a
    ld a, (rest_confirm_card_id)
    and #CARD_UPGRADED_BIT
    ld (rest_pick_cost_upgraded), a
    ld a, (rest_confirm_card_id)
    and #CARD_ID_MASK
    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (rest_pick_cost_digit), a
    ld a, (rest_pick_tmp_x)
    ld c, a
    ld b, #(REST_CARD_Y+2)
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #15                        ;; pen 15 = Bright White (PALETTE0)
    ld a, (rest_pick_cost_upgraded)
    or a
    jr z, rdcc_color_set
    ld b, #8                         ;; upgraded card: Bright Yellow (pen 8)
rdcc_color_set:
    ld a, (rest_pick_cost_digit)
    jp sys_text_draw_small_char_number

;;-----------------------------------------------------------------
;; rest_draw_result (internal)
;;   Shared by REST_STATE_RESULT and REST_STATE_NOTICE: shows rest_msg_ptr
;;   plus a generic "press any key" line.
;;   Modified: AF, BC, DE, HL
rest_draw_result:
    call game_draw_generic_background
    call game_draw_band_background   ;; same strip as REST_STATE_CHOICE,
                                      ;; per user direction
    call game_combat_draw_topbar

    ;; Message line ("HEALED n HP" / "CARD UPGRADED!" / "DECK FULLY
    ;; UPGRADED"), centred horizontally, + a heart after it. Draw and
    ;; measure THIS before touching rest_buf below — the HEAL path points
    ;; rest_msg_ptr AT rest_buf itself (ruc_do_heal), so building the life
    ;; string first would silently corrupt the message it's still reading.
    ld hl, (rest_msg_ptr)
    call sys_text_str_length
    add a, a
    ld (rest_result_w), a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld (rest_result_x), a
    ld c, a
    ld b, #REST_RESULT_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (rest_msg_ptr)
    ld c, #0
    call sys_text_draw_string

    ld a, (rest_result_x)
    ld hl, #rest_result_w
    add a, (hl)
    inc a                       ;; +1px gap before the heart
    ld c, a
    ld b, #REST_RESULT_Y
    call rest_draw_heart_icon

    ;; Arrow between the two lines, centred in the gap and on screen.
    ld b, #REST_RESULT_ARROW_Y
    ld c, #REST_RESULT_ARROW_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    call cpct_drawSprite_asm

    ;; Life line, centred horizontally (same as the message above), + a
    ;; heart. Y unchanged (REST_LIFE_Y) — only the message was asked to
    ;; move up.
    call rest_build_life_str
    ld hl, #rest_buf
    call sys_text_str_length
    add a, a
    ld (rest_result_w), a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld (rest_result_x), a
    ld c, a
    ld b, #REST_LIFE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_buf
    ld c, #0
    call sys_text_draw_string

    ld a, (rest_result_x)
    ld hl, #rest_result_w
    add a, (hl)
    inc a
    ld c, a
    ld b, #REST_LIFE_Y
    call rest_draw_heart_icon

    ;; "PRESS ANY KEY" moved to the bottom hint line, like the CHOICE
    ;; screen's own tip (REST_HINT_Y/REST_HINT_X), per user direction —
    ;; was fixed 18px below the message line.
    ld b, #REST_HINT_Y
    ld c, #REST_HINT_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #rest_s_press_key
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; rest_do_heal (internal)
;;   Heals pc_state+pc_life by max_life*REST_HEAL_NUM/REST_HEAL_DEN
;;   (clamped to max_life), and builds "HEALED n HP" into rest_buf.
;;   Modified: AF, BC, DE, HL
rest_do_heal:
    ld a, (pc_state+pc_life)
    ld (rest_life_before), a

    ld a, (pc_state+pc_max_life)
    ld l, a
    ld h, #0
    ld d, h
    ld e, l
    add hl, hl                      ;; hl = 2 * max_life
    add hl, de                      ;; hl = 3 * max_life (REST_HEAL_NUM)
    ld b, #0                        ;; b = quotient so far
rdh_div_loop:
    ld a, l
    sub #REST_HEAL_DEN
    ld c, a
    ld a, h
    sbc a, #0
    jr c, rdh_div_done
    ld l, c
    ld h, a
    inc b
    jr rdh_div_loop
rdh_div_done:
    ld a, b
    ld (rest_heal_amount), a

    ld b, a
    ld a, (pc_state+pc_life)
    add a, b
    ld c, a                         ;; c = life + heal (unclamped)
    ld a, (pc_state+pc_max_life)
    cp c
    jr nc, rdh_use_sum              ;; max_life >= sum: sum is fine
    ld c, a                         ;; else clamp to max_life
rdh_use_sum:
    ld a, c
    ld (pc_state+pc_life), a

    ld hl, #rest_s_life_prefix
    ld de, #rest_buf
    call sys_text_str_copy
    ld a, (rest_life_before)
    call gc_num2asc
    ld hl, #rest_s_life_slash
    call sys_text_str_copy
    ld a, (pc_state+pc_life)        ;; the just-clamped new value
    call gc_num2asc
    xor a
    ld (de), a
    ret

;;-----------------------------------------------------------------
;;
;; game_rest_update
;;
;;  Called every frame while _app_state==4 (app.s). Dispatches on
;;  rest_state to the matching sub-screen's input handler.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_rest_update::
    ld a, (rest_state)
    cp #REST_STATE_CHOICE
    jp z, rest_update_choice
    cp #REST_STATE_PICKER
    jp z, rest_update_picker
    cp #REST_STATE_CONFIRM
    jp z, rest_update_confirm
    jp rest_update_waitkey          ;; RESULT or NOTICE

;;-----------------------------------------------------------------
;; rest_update_choice (internal)
;;   Left/Right toggles rest_sel between HEAL(0)/UPGRADE(1), Space
;;   confirms. Debounced (rest_input_locked), same pattern as reward.s.
rest_update_choice:
    ld a, (rest_input_locked)
    or a
    jr z, ruc_dispatch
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
    ld (rest_input_locked), a
    ret
ruc_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, ruc_right
    ld a, (rest_sel)
    or a
    jr z, ruc_locked
    dec a
    ld (rest_sel), a
    call rest_draw_selection_arrow
    jr ruc_locked
ruc_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, ruc_space
    ld a, (rest_sel)
    cp #1
    jr z, ruc_locked
    inc a
    ld (rest_sel), a
    call rest_draw_selection_arrow
ruc_locked:
    ld a, #1
    ld (rest_input_locked), a
    ret
ruc_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (rest_input_locked), a
    ld a, (rest_sel)
    or a
    jr z, ruc_do_heal

    call rest_build_pick_list
    ld a, (rest_pick_count)
    or a
    jr nz, ruc_enter_picker
    ld hl, #rest_s_notice_full
    ld (rest_msg_ptr), hl
    ld a, #REST_STATE_NOTICE
    ld (rest_state), a
    jp rest_draw_result
ruc_enter_picker:
    xor a
    ld (rest_pick_cursor), a
    ld a, #REST_STATE_PICKER
    ld (rest_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp rest_draw_picker
ruc_do_heal:
    call rest_do_heal
    ld hl, #rest_buf
    ld (rest_msg_ptr), hl
    ld a, #REST_STATE_RESULT
    ld (rest_state), a
    jp rest_draw_result

;;-----------------------------------------------------------------
;; rest_update_picker (internal)
;;   Left/Right/Up/Down move rest_pick_cursor (no wrap; Up/Down step by
;;   REST_PICK_COLS, same linear index the grid renders from -- crossing a
;;   page boundary is just a side effect of rest_draw_picker recomputing
;;   the page from the cursor, no special-casing needed here). Space picks
;;   the current card and moves to REST_STATE_CONFIRM, Esc goes back to
;;   REST_STATE_CHOICE.
rest_update_picker:
    ld a, (rest_input_locked)
    or a
    jr z, rup_dispatch
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_CursorUp
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_CursorDown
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
    ld (rest_input_locked), a
    ret
rup_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, rup_right
    ld a, (rest_pick_cursor)
    or a
    jr z, rup_locked
    dec a
    call rest_pick_move_cursor
    jr rup_locked
rup_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, rup_up
    ld a, (rest_pick_count)
    dec a
    ld b, a                          ;; b = max valid cursor (count-1)
    ld a, (rest_pick_cursor)
    cp b
    jr z, rup_locked
    inc a
    call rest_pick_move_cursor
    jr rup_locked
rup_up:
    ld hl, #Key_CursorUp
    call cpct_isKeyPressed_asm
    or a
    jr z, rup_down
    ld a, (rest_pick_cursor)
    cp #REST_PICK_COLS
    jr c, rup_locked                 ;; already in the top row: no wrap
    sub #REST_PICK_COLS
    call rest_pick_move_cursor
    jr rup_locked
rup_down:
    ld hl, #Key_CursorDown
    call cpct_isKeyPressed_asm
    or a
    jr z, rup_space
    ld a, (rest_pick_cursor)
    add a, #REST_PICK_COLS
    ld hl, #rest_pick_count
    cp (hl)
    jr nc, rup_locked                 ;; would land past the last card: no wrap
    call rest_pick_move_cursor
rup_locked:
    ld a, #1
    ld (rest_input_locked), a
    ret
rup_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    jr z, rup_esc
    ld a, #1
    ld (rest_input_locked), a
    ld a, (rest_pick_cursor)
    ld hl, #rest_pick_list
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (rest_pick_deck_idx), a
    ld a, #REST_STATE_CONFIRM
    ld (rest_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp rest_draw_confirm
rup_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (rest_input_locked), a
    ld a, #REST_STATE_CHOICE
    ld (rest_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp rest_draw_choice

;;-----------------------------------------------------------------
;; rest_update_confirm (internal)
;;   Space applies CARD_UPGRADED_BIT to run_deck[rest_pick_deck_idx] and
;;   moves to REST_STATE_RESULT. Esc goes back to REST_STATE_PICKER
;;   without applying anything.
rest_update_confirm:
    ld a, (rest_input_locked)
    or a
    jr z, ruco_dispatch
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (rest_input_locked), a
    ret
ruco_dispatch:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    jr z, ruco_esc
    ld a, #1
    ld (rest_input_locked), a
    ld a, (rest_pick_deck_idx)
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    or #CARD_UPGRADED_BIT
    ld (hl), a
    ld hl, #rest_s_upgraded
    ld (rest_msg_ptr), hl
    ld a, #REST_STATE_RESULT
    ld (rest_state), a
    jp rest_draw_result
ruco_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (rest_input_locked), a
    ld a, #REST_STATE_PICKER
    ld (rest_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp rest_draw_picker

;;-----------------------------------------------------------------
;; rest_update_waitkey (internal)
;;   Shared by REST_STATE_RESULT (any key -> map, node consumed) and
;;   REST_STATE_NOTICE (any key -> back to REST_STATE_CHOICE, node NOT
;;   consumed since nothing happened).
rest_update_waitkey:
    call cpct_isAnyKeyPressed_asm
    ret z
    ld a, #1
    ld (_app_space_locked), a
    ld a, (rest_state)
    cp #REST_STATE_NOTICE
    jr z, ruw_back_choice

    call game_map_confirm_move
    call game_map_mark_visited
    xor a
    ld (_app_state), a
    call game_draw_generic_background
    jp game_map_render_all
ruw_back_choice:
    ld a, #REST_STATE_CHOICE
    ld (rest_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp rest_draw_choice
