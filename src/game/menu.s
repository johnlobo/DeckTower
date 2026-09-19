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

.module game_menu

.include "cpctelera.h.s"
.include "game/menu.h.s"
.include "game/combat.h.s"      ;; S_CARDS_WIDTH/HEIGHT
.include "game/cards_data.h.s"  ;; CARDS_COUNT, CARD_ID_MASK
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

menu_state::          .db 0
menu_sel:             .db 0     ;; MENU_STATE_MAIN: 0=JUGAR,1=MAZO,2=AYUDA
menu_input_locked:    .db 0

menu_pick_cursor:      .db 0    ;; MENU_STATE_DECK: card id directly, 0..CARDS_COUNT-1
menu_pick_cursor_local: .db 0
menu_pick_page:        .db 0
menu_pick_page_start:  .db 0
menu_pick_total_pages: .db 0
menu_pick_old_page:    .db 0
menu_pick_grid_i:      .db 0
menu_pick_tmp_x:       .db 0
menu_pick_tmp_y:       .db 0
menu_pick_box_pattern: .db 0
menu_pick_box_x:       .db 0
menu_pick_box_y:       .db 0
menu_pick_box_valid:   .db 0
menu_pick_card_id:     .db 0
menu_pick_cost_digit:  .db 0

menu_s_play: .asciz "JUGAR"
menu_s_deck: .asciz "MAZO"
menu_s_help: .asciz "AYUDA"
menu_s_hint_deck: .asciz "ESC: VOLVER"
menu_s_page_prefix: .asciz "PAGE "
menu_s_page_slash:  .asciz "/"
menu_s_help_title: .asciz "AYUDA"
menu_s_help1: .asciz "IZQ/DER: NAVEGAR"
menu_s_help2: .asciz "ARRIBA/ABAJO: SALTAR FILA"
menu_s_help3: .asciz "ESPACIO: CONFIRMAR / JUGAR CARTA"
menu_s_help4: .asciz "RETURN: FIN DE TURNO"
menu_s_help5: .asciz "ESC: CANCELAR / VOLVER"
menu_s_help6: .asciz "PULSA UNA TECLA PARA VOLVER"
menu_buf: .ds 20

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_menu_start
;;
;;  Entry point for the main menu — called once from game/app.s's
;;  game_app_init (after the boot prompt), and again from gau_defeat
;;  whenever a run ends (Esc->Y abandon or a real defeat). Sets
;;  _app_state=APP_STATE_MENU; app.s dispatches to game_menu_update from
;;  there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_menu_start::
    ld a, #1                 ;; locked, not 0 -- a key still held from
    ld (menu_input_locked), a ;; whatever screen led here (boot's "PRESS
                               ;; ANY KEY", or combat's Esc->Y) must be
                               ;; released once before the menu reacts to
                               ;; it, same reasoning as mum_space/mud_esc
                               ;; locking before every OTHER transition
                               ;; this module makes
    xor a
    ld (menu_sel), a
    ld a, #MENU_STATE_MAIN
    ld (menu_state), a
    ld a, #APP_STATE_MENU
    ld (_app_state), a
    call sys_sound_start_menu_music
    jp menu_draw_main

;;-----------------------------------------------------------------
;; menu_draw_main (internal)
;;   Unpacks menu02.png's background straight onto the screen, draws the
;;   three option labels, then the selector arrow.
;;   Modified: AF, BC, DE, HL
menu_draw_main:
    ld hl, #_menu_bg_pack_end
    call sys_compression_unpack_screen

    ld hl, #menu_s_play
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #MENU_OPTION_COL_W
    sub b
    srl a
    add a, #MENU_OPTION_COL0_X
    ld c, a
    ld b, #MENU_OPTION_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_play
    ld c, #0
    call sys_text_draw_string

    ld hl, #menu_s_deck
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #MENU_OPTION_COL_W
    sub b
    srl a
    add a, #MENU_OPTION_COL1_X
    ld c, a
    ld b, #MENU_OPTION_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_deck
    ld c, #0
    call sys_text_draw_string

    ld hl, #menu_s_help
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #MENU_OPTION_COL_W
    sub b
    srl a
    add a, #MENU_OPTION_COL2_X
    ld c, a
    ld b, #MENU_OPTION_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help
    ld c, #0
    call sys_text_draw_string

    jp menu_draw_arrow

;;-----------------------------------------------------------------
;; menu_draw_arrow (internal)
;;   Redraws the selector arrow above whichever option menu_sel points at
;;   — erases the whole arrow row first, same convention as reward.s/
;;   rest.s's own selection-arrow redraw.
;;   Modified: AF, BC, DE, HL
menu_draw_arrow:
    ld b, #MENU_ARROW_Y
    ld c, #MENU_ARROW_ERASE_X
    ld d, #S_ARROW_HEIGHT
    ld e, #MENU_ARROW_ERASE_W
    call gc_erase_row

    ld a, (menu_sel)
    or a
    jr z, mda_col0
    cp #1
    jr z, mda_col1
    ld a, #MENU_ARROW_COL2_X
    jr mda_x_ready
mda_col1:
    ld a, #MENU_ARROW_COL1_X
    jr mda_x_ready
mda_col0:
    ld a, #MENU_ARROW_COL0_X
mda_x_ready:
    ld c, a
    ld b, #MENU_ARROW_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;;
;; game_menu_update
;;
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_menu_update::
    ld a, (menu_state)
    cp #MENU_STATE_MAIN
    jp z, mnu_update_main
    cp #MENU_STATE_DECK
    jp z, mnu_update_deck
    jp mnu_update_help

;;-----------------------------------------------------------------
;; mnu_update_main (internal)
;;   Left/Right moves menu_sel (no wrap), Space activates it.
mnu_update_main:
    ld a, (menu_input_locked)
    or a
    jr z, mum_dispatch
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
    ld (menu_input_locked), a
    ret
mum_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, mum_right
    ld a, (menu_sel)
    or a
    jr z, mum_locked
    dec a
    ld (menu_sel), a
    call menu_draw_arrow
    jr mum_locked
mum_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, mum_space
    ld a, (menu_sel)
    cp #(MENU_ITEM_COUNT-1)
    jr z, mum_locked
    inc a
    ld (menu_sel), a
    call menu_draw_arrow
mum_locked:
    ld a, #1
    ld (menu_input_locked), a
    ret
mum_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (menu_input_locked), a
    ld a, (menu_sel)
    or a
    jp z, mnu_start_game
    cp #MENU_ITEM_DECK
    jp z, mnu_enter_deck
    jp mnu_enter_help

;;-----------------------------------------------------------------
;; mnu_start_game (internal)
;;   "JUGAR" — the only place a run actually (re)starts: fresh run, fresh
;;   combat/player state, fresh map, same trio game_app_init used to run
;;   unconditionally at boot before this screen existed.
;;   Modified: AF, BC, DE, HL
mnu_start_game:
    call game_run_init_new
    call game_combat_init
    call sys_sound_start_game_music
    xor a
    ld (_app_state), a
    jp game_map_init

;;-----------------------------------------------------------------
;; mnu_enter_help (internal)
mnu_enter_help:
    ld a, #MENU_STATE_HELP
    ld (menu_state), a
    call game_draw_generic_background
    jp menu_draw_help

;;-----------------------------------------------------------------
;; menu_draw_help (internal)
;;   Modified: AF, BC, DE, HL
menu_draw_help:
    ld hl, #menu_s_help_title
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #MENU_HELP_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help_title
    ld c, #10       ;; sys/text.s swap-colour index 10 = Sky Blue
    call sys_text_draw_string

    ld b, #MENU_HELP_LINE_Y0
    ld c, #MENU_HELP_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help1
    ld c, #0
    call sys_text_draw_string

    ld b, #(MENU_HELP_LINE_Y0+MENU_HELP_LINE_SPACING)
    ld c, #MENU_HELP_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help2
    ld c, #0
    call sys_text_draw_string

    ld b, #(MENU_HELP_LINE_Y0+MENU_HELP_LINE_SPACING*2)
    ld c, #MENU_HELP_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help3
    ld c, #0
    call sys_text_draw_string

    ld b, #(MENU_HELP_LINE_Y0+MENU_HELP_LINE_SPACING*3)
    ld c, #MENU_HELP_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help4
    ld c, #0
    call sys_text_draw_string

    ld b, #(MENU_HELP_LINE_Y0+MENU_HELP_LINE_SPACING*4)
    ld c, #MENU_HELP_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help5
    ld c, #0
    call sys_text_draw_string

    ld b, #(MENU_HELP_LINE_Y0+MENU_HELP_LINE_SPACING*6)
    ld c, #MENU_HELP_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_help6
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mnu_update_help (internal)
;;   Any key back to MENU_STATE_MAIN.
mnu_update_help:
    call cpct_isAnyKeyPressed_asm
    or a
    ret z
    jp mnu_back_to_main

;;-----------------------------------------------------------------
;; mnu_back_to_main (internal)
mnu_back_to_main:
    ld a, #MENU_STATE_MAIN
    ld (menu_state), a
    jp menu_draw_main

;;-----------------------------------------------------------------
;; mnu_enter_deck (internal)
mnu_enter_deck:
    xor a
    ld (menu_pick_cursor), a
    ld a, #MENU_STATE_DECK
    ld (menu_state), a
    call game_draw_generic_background
    jp menu_draw_picker

;;-----------------------------------------------------------------
;; menu_calc_page (internal)
;;   Same as rest.s's rest_calc_page, over CARDS_COUNT instead of a
;;   filtered list.
;;   Modified: AF, BC, DE, HL
menu_calc_page:
    ld a, (menu_pick_cursor)
    ld b, #0
mcp_loop:
    cp #MENU_PICK_PAGE_SIZE
    jr c, mcp_done
    sub #MENU_PICK_PAGE_SIZE
    inc b
    jr mcp_loop
mcp_done:
    ld (menu_pick_cursor_local), a
    ld a, b
    ld (menu_pick_page), a
    ld h, #MENU_PICK_PAGE_SIZE
    ld e, a
    call sys_util_h_times_e
    ld a, l
    ld (menu_pick_page_start), a

    ld a, #CARDS_COUNT
    ld b, #0
mcp_tp_loop:
    cp #MENU_PICK_PAGE_SIZE
    jr c, mcp_tp_check
    sub #MENU_PICK_PAGE_SIZE
    inc b
    jr mcp_tp_loop
mcp_tp_check:
    or a
    jr z, mcp_tp_store
    inc b
mcp_tp_store:
    ld a, b
    ld (menu_pick_total_pages), a
    ret

;;-----------------------------------------------------------------
;; menu_pick_row_col (internal)
;;   Input: A = index within a page (0..MENU_PICK_PAGE_SIZE-1)
;;   Output: B = row, C = col
;;   Modified: AF, BC
menu_pick_row_col:
    ld b, #0
mprc_loop:
    cp #MENU_PICK_COLS
    jr c, mprc_done
    sub #MENU_PICK_COLS
    inc b
    jr mprc_loop
mprc_done:
    ld c, a
    ret

;;-----------------------------------------------------------------
;; menu_draw_page_label (internal)
;;   "PAGE n/m" (1-based). Only called when menu_pick_total_pages>1.
;;   Modified: AF, BC, DE, HL
menu_draw_page_label:
    ld hl, #menu_s_page_prefix
    ld de, #menu_buf
    call sys_text_str_copy
    ld a, (menu_pick_page)
    inc a
    call gc_num2asc
    ld hl, #menu_s_page_slash
    call sys_text_str_copy
    ld a, (menu_pick_total_pages)
    call gc_num2asc
    xor a
    ld (de), a
    ld b, #MENU_PICK_PAGE_LABEL_Y
    ld c, #MENU_PICK_PAGE_LABEL_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_buf
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; menu_draw_picker (internal)
;;   Full redraw of the current page: erases the grid area, draws every
;;   card id on that page (grid index == card id, no indirection — every
;;   id in the catalog is shown), the yellow selector box, that card's
;;   description, the hint, and (if >1 page) the page label. Same
;;   structure as rest.s's rest_draw_picker.
;;   Modified: AF, BC, DE, HL
menu_draw_picker:
    call menu_calc_page

    ld b, #(MENU_PICK_CARD_Y0-(MENU_PICK_BOX_HPAD/2))
    ld c, #0
    ld d, #(MENU_PICK_ROW_SPACING*(MENU_PICK_ROWS_MAX-1)+S_CARDS_HEIGHT+MENU_PICK_BOX_HPAD)
    ld e, #80
    call gc_erase_row

    xor a
    ld (menu_pick_grid_i), a
mdp_grid_loop:
    ld a, (menu_pick_page_start)
    ld b, a
    ld a, (menu_pick_grid_i)
    cp #MENU_PICK_PAGE_SIZE
    jp nc, mdp_grid_done
    add a, b                        ;; a = absolute index = card id
    cp #CARDS_COUNT
    jp nc, mdp_grid_done             ;; past the last card

    push af                         ;; stash card id
    ld a, (menu_pick_grid_i)
    call menu_pick_row_col           ;; local index -> b=row,c=col
    push bc
    ld a, c
    ld h, #MENU_PICK_COL_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MENU_PICK_X0
    ld (menu_pick_tmp_x), a
    pop bc
    push bc
    ld a, b
    ld h, #MENU_PICK_ROW_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MENU_PICK_CARD_Y0
    ld (menu_pick_tmp_y), a
    pop bc

    pop af                          ;; card id back
    ld (menu_pick_card_id), a

    ld a, (menu_pick_tmp_y)
    ld b, a
    ld a, (menu_pick_tmp_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (menu_pick_card_id)
    call gc_draw_card

    ;; cost badge, top-left corner — same convention as rest.s's picker
    ld a, (menu_pick_card_id)
    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (menu_pick_cost_digit), a
    ld a, (menu_pick_tmp_x)
    ld c, a
    ld a, (menu_pick_tmp_y)
    inc a
    inc a
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #15                       ;; pen 15 = Bright White (PALETTE0)
    ld a, (menu_pick_cost_digit)
    call sys_text_draw_small_char_number

    ld a, (menu_pick_grid_i)
    inc a
    ld (menu_pick_grid_i), a
    jp mdp_grid_loop
mdp_grid_done:

    ld b, #MENU_PICK_PAGE_LABEL_Y
    ld c, #MENU_PICK_PAGE_LABEL_X
    ld d, #9
    ld e, #24
    call gc_erase_row
    ld a, (menu_pick_total_pages)
    cp #1
    jr z, mdp_no_label
    call menu_draw_page_label
mdp_no_label:

    xor a
    ld (menu_pick_box_valid), a
    call menu_pick_draw_box
    call menu_pick_draw_desc

    ld b, #MENU_PICK_HINT_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #menu_s_hint_deck
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; menu_pick_draw_box (internal)
;;   XOR-draws the selector box at menu_pick_cursor_local's grid cell.
;;   Modified: AF, BC, DE, HL
menu_pick_draw_box:
    ld h, #8                        ;; pen 8 = firmware colour 24, bright yellow
    ld l, #8
    call sys_render_pen_solid_byte
    ld a, l
    ld (menu_pick_box_pattern), a

    ld a, (menu_pick_cursor_local)
    call menu_pick_row_col
    push bc
    ld a, c
    ld h, #MENU_PICK_COL_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MENU_PICK_X0
    sub #(MENU_PICK_BOX_WPAD/2)
    ld (menu_pick_tmp_x), a
    ld (menu_pick_box_x), a
    pop bc
    push bc
    ld a, b
    ld h, #MENU_PICK_ROW_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MENU_PICK_CARD_Y0
    sub #(MENU_PICK_BOX_HPAD/2)
    ld (menu_pick_tmp_y), a
    ld (menu_pick_box_y), a
    pop bc

    call menu_pick_xor_box_at_tmp
    ld a, #1
    ld (menu_pick_box_valid), a
    ret

;;-----------------------------------------------------------------
;; menu_pick_erase_box (internal)
;;   Modified: AF, BC, DE, HL
menu_pick_erase_box:
    ld a, (menu_pick_box_valid)
    or a
    ret z
    ld a, (menu_pick_box_x)
    ld (menu_pick_tmp_x), a
    ld a, (menu_pick_box_y)
    ld (menu_pick_tmp_y), a
    jp menu_pick_xor_box_at_tmp

;;-----------------------------------------------------------------
;; menu_pick_xor_box_at_tmp (internal)
;;   Modified: AF, BC, DE, HL
menu_pick_xor_box_at_tmp:
    ld a, (menu_pick_tmp_y)
    ld b, a
    ld a, (menu_pick_tmp_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #(S_CARDS_HEIGHT+MENU_PICK_BOX_HPAD-1)
    ld c, #(S_CARDS_WIDTH+MENU_PICK_BOX_WPAD)
    ld a, (menu_pick_box_pattern)
    jp sys_render_draw_box_xor

;;-----------------------------------------------------------------
;; menu_pick_draw_desc (internal)
;;   Modified: AF, BC, DE, HL
menu_pick_draw_desc:
    ld b, #MENU_PICK_DESC_Y
    ld c, #0
    ld d, #9
    ld e, #80
    call gc_erase_row

    ld a, (menu_pick_cursor)
    ld b, #MENU_PICK_DESC_Y
    ld c, #2
    jp gc_draw_card_desc

;;-----------------------------------------------------------------
;; menu_pick_move_cursor (internal)
;;   Input: A = new menu_pick_cursor value
;;   Modified: AF, BC, DE, HL
menu_pick_move_cursor:
    ld (menu_pick_cursor), a
    ld a, (menu_pick_page)
    ld (menu_pick_old_page), a
    call menu_calc_page
    ld a, (menu_pick_page)
    ld hl, #menu_pick_old_page
    cp (hl)
    jr nz, mpmc_full_regrid
    call menu_pick_erase_box
    call menu_pick_draw_box
    jp menu_pick_draw_desc
mpmc_full_regrid:
    jp menu_draw_picker

;;-----------------------------------------------------------------
;; mnu_update_deck (internal)
;;   Left/Right/Up/Down move menu_pick_cursor (no wrap; Up/Down step by
;;   MENU_PICK_COLS), Esc back to MENU_STATE_MAIN.
mnu_update_deck:
    ld a, (menu_input_locked)
    or a
    jr z, mud_dispatch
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
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (menu_input_locked), a
    ret
mud_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, mud_right
    ld a, (menu_pick_cursor)
    or a
    jr z, mud_locked
    dec a
    call menu_pick_move_cursor
    jr mud_locked
mud_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, mud_up
    ld a, (menu_pick_cursor)
    cp #(CARDS_COUNT-1)
    jr z, mud_locked
    inc a
    call menu_pick_move_cursor
    jr mud_locked
mud_up:
    ld hl, #Key_CursorUp
    call cpct_isKeyPressed_asm
    or a
    jr z, mud_down
    ld a, (menu_pick_cursor)
    cp #MENU_PICK_COLS
    jr c, mud_locked
    sub #MENU_PICK_COLS
    call menu_pick_move_cursor
    jr mud_locked
mud_down:
    ld hl, #Key_CursorDown
    call cpct_isKeyPressed_asm
    or a
    jr z, mud_esc
    ld a, (menu_pick_cursor)
    add a, #MENU_PICK_COLS
    cp #CARDS_COUNT
    jr nc, mud_locked
    call menu_pick_move_cursor
mud_locked:
    ld a, #1
    ld (menu_input_locked), a
    ret
mud_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (menu_input_locked), a
    jp mnu_back_to_main
