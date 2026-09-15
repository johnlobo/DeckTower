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
.include "game/market.h.s"       ;; S_MARKET_WIDTH/HEIGHT — SKIP reuses
                                  ;; market_pack frame 0 (exit icon)
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

reward_card_ids: .ds 3
reward_sel::     .db 0
reward_gold_awarded: .dw 0
reward_input_locked: .db 0

reward_s_title:    .asciz "REWARD"
reward_s_subtitle: .asciz "CHOOSE A CARD"
reward_s_gold:  .asciz "GOLD FOUND: "
reward_s_hint:  .asciz "SPACE: CONFIRM"
reward_s_skip:  .asciz "SKIP"
reward_s_skip_desc: .asciz "TAKE NO CARD THIS TIME"
reward_buf: .ds 20
grd_gold_icon_x: .db 0             ;; stashed x for the coin icon, computed
                                    ;; from the "GOLD FOUND: n" string's own
                                    ;; length so it sits right after the
                                    ;; number, wherever that ends up
reward_cost_digit: .db 0
grd_cost_upgraded: .db 0           ;; non-zero if the card being drawn carries CARD_UPGRADED_BIT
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

    call game_draw_generic_background
    call grd_draw_band
    jp game_reward_draw_all

;;-----------------------------------------------------------------
;; grd_draw_band (internal)
;;   Draws the decorative band (assets/maps/band.tmx — one 8px-tall row,
;;   same shared tileset as the backgrounds) at x=0, y=176, per user
;;   direction. Must run after game_draw_generic_background, which leaves
;;   the 20x25 view configured — gc_set_tilemap_band reconfigures
;;   easytilemaps for this 20x1 view first (game/combat.s).
;;   Modified: AF, BC, DE, HL
grd_draw_band:
    call gc_set_tilemap_band
    ld b, #176
    ld c, #0
    ld de, #0xC000
    call cpct_getScreenPtr_asm      ;; hl = screen addr for (x=0,y=176) —
                                     ;; drawTilemap4x8_ag_asm wants its
                                     ;; dest in HL, NOT DE (unlike
                                     ;; cpct_drawSprite_asm/sys_text_draw_
                                     ;; string's DE convention used
                                     ;; elsewhere in this file — the earlier
                                     ;; "ex de,hl" here was copy-pasted from
                                     ;; those and swapped the computed
                                     ;; address into DE, which the very next
                                     ;; line then overwrote with the tilemap
                                     ;; pointer — HL was left holding the
                                     ;; untouched 0xC000 input, so the band
                                     ;; always drew at the top of the screen
                                     ;; regardless of Y. Real bug, user-
                                     ;; reported.
    ld de, #_g_band_tilemap
    jp cpct_etm_drawTilemap4x8_ag_asm

;;-----------------------------------------------------------------
;; game_reward_draw_all (internal)
;;   Full redraw: topbar, title, gold line, the 3 cards, the selection
;;   arrow, the selected card's description, and the key hint.
;;   Modified: AF, BC, DE, HL
game_reward_draw_all:
    call game_combat_draw_topbar      ;; was missing entirely — per user
                                       ;; direction, every non-combat screen
                                       ;; shows it too (see game/ui.s)

    ld hl, #reward_s_title
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #REWARD_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_s_title
    ld c, #REWARD_TITLE_PEN          ;; Sky Blue, per user direction
    call sys_text_draw_string

    ld hl, #reward_s_gold
    ld de, #reward_buf
    call sys_text_str_copy
    ld hl, (reward_gold_awarded)
    call gc_word2asc
    xor a
    ld (de), a

    ;; coin icon (topbar_icons.png, same sprite as the topbar's own gold
    ;; badge) goes AFTER the number now, per user direction — figure out
    ;; where the string ends (its length varies with the gold amount) and
    ;; stash that x before the draw clobbers everything.
    ld hl, #reward_buf
    call sys_text_str_length        ;; a = char count
    add a, a                        ;; * FONT_WIDTH(2) = byte width
    add a, #6                       ;; + the text's own x start
    ld (grd_gold_icon_x), a

    ld b, #REWARD_GOLD_Y
    ld c, #6                        ;; was 2, +4 bytes (8px) per user
                                     ;; direction — clears the generic
                                     ;; background's left border column
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_buf
    ld c, #2                        ;; orange, matches the combat energy line
    call sys_text_draw_string

    ld b, #REWARD_GOLD_Y
    ld a, (grd_gold_icon_x)
    add a, #1                       ;; 1-byte gap after the number
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #(_s_topbar_icons_0+TOPBAR_ICON_GOLD*S_TOPBAR_ICONS_WIDTH*S_TOPBAR_ICONS_HEIGHT)
    ld c, #S_TOPBAR_ICONS_WIDTH
    ld b, #S_TOPBAR_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld hl, #reward_s_subtitle
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #REWARD_SUBTITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_s_subtitle
    ld c, #0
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

    ;; SKIP — 4th selectable option, no card sprite, same spacing as the
    ;; cards. Icon drawn first, text after, per user direction.
    ;; market.png frame 0 (exit icon), reused here for SKIP. Unpack
    ;; market_pack, draw frame 0 (_scratch_buf+0). See src/sys/
    ;; compression.h.s.
    ld hl, #_market_pack_end
    ld de, #(S_MARKET_WIDTH * S_MARKET_HEIGHT * 2)
    call sys_compression_unpack

    ld b, #REWARD_SKIP_IMG_Y
    ld c, #REWARD_SKIP_IMG_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_scratch_buf
    ld c, #S_MARKET_WIDTH
    ld b, #S_MARKET_HEIGHT
    call cpct_drawSprite_asm

    ld b, #REWARD_CARD_Y
    ld c, #(REWARD_SKIP_IMG_X+4)    ;; centred under the icon: skip_img_x +
                                     ;; (S_MARKET_WIDTH(16)-skip_text_width
                                     ;; (4 chars * FONT_WIDTH(2) = 8))/2 = +4.
                                     ;; Was the other way round (icon centred
                                     ;; under a fixed text x) — per user
                                     ;; direction, now the text centres
                                     ;; under the fixed icon instead.
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_s_skip
    ld c, #0
    call sys_text_draw_string

    ld b, #REWARD_HINT_Y
    ld c, #5                        ;; was 2, then 6 (+4 bytes); now -1
                                     ;; byte (2px) per user direction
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

    ;; cost badge, top-left corner — Bright Cyan (pen 12) for normal cards,
    ;; Bright Yellow (pen 8) for upgraded ones, matching combat.s's
    ;; gc_draw_hand_card_y (pen 5/Orange used to match the card corner's
    ;; own background exactly, making the digit invisible — real bug,
    ;; found via a reward-screen screenshot showing the corner patch with
    ;; no visible number).
    ld a, (grd_card_id)
    and #CARD_UPGRADED_BIT
    ld (grd_cost_upgraded), a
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
    ex de, hl                       ;; DE = dst -- do not clobber D/E below
    ld b, #15                       ;; pen 15 = Bright White (PALETTE0)
    ld a, (grd_cost_upgraded)
    or a
    jr z, grd_cost_color_set
    ld b, #8                        ;; upgraded cards: Bright Yellow (pen 8)
grd_cost_color_set:
    ld a, (reward_cost_digit)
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
    ld e, #(REWARD_SKIP_IMG_X+(S_MARKET_WIDTH-S_ARROW_WIDTH)/2+S_ARROW_WIDTH-REWARD_CARD_X0)
                                     ;; spans X0 to past whichever arrow
                                     ;; position sits furthest right — now
                                     ;; the SKIP-centred one (60+7=67), not
                                     ;; the old card-grid formula (63),
                                     ;; since it moved right of the grid
                                     ;; slot to centre on the wider icon
    call gc_erase_row               ;; SKIP option — gc_erase_row auto-
                                     ;; chunks, no 64-byte cap worry here

    ld a, (reward_sel)
    cp #3
    jr z, grds_skip_x                ;; SKIP: centre on the icon's own
                                      ;; width, not the card-grid slot —
                                      ;; per user direction (S_MARKET_
                                      ;; WIDTH(16) is wider than a card)
    ld h, #REWARD_CARD_SPACING
    ld e, a
    call sys_util_h_times_e         ;; l = sel * spacing — cards 0-2
    ld a, l
    add a, #REWARD_CARD_X0
    jr grds_x_done
grds_skip_x:
    ld a, #(REWARD_SKIP_IMG_X+(S_MARKET_WIDTH-S_ARROW_WIDTH)/2)  ;; 56+4=60
grds_x_done:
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
    ld c, #6                        ;; matches the text's own x start
                                     ;; below (grdd_card / SKIP's desc)
    ld d, #9
    ld e, #58                       ;; longest description string is 29
                                     ;; chars (PRECISE SLASH:...VUL,
                                     ;; game/cards_data.s) * FONT_WIDTH(2) —
                                     ;; was c=0 e=80 (whole screen row),
                                     ;; per user direction: don't exceed
                                     ;; the max content width, or it paints
                                     ;; over the generic background's
                                     ;; border columns
    call gc_erase_row               ;; erase the previous description first
                                     ;; (chunks into <=32-byte pieces —
                                     ;; cpct_drawSolidBox_asm's own width
                                     ;; cap is 64, see combat.s's gotcha)

    ;; SKIP has no card id to look up — draw its text plain white and stop
    ld a, (reward_sel)
    cp #3
    jr nz, grdd_card
    ld b, #REWARD_DESC_Y
    ld c, #6                        ;; was 2, +4 bytes (8px) per user
                                     ;; direction
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #reward_s_skip_desc
    ld c, #0
    jp sys_text_draw_string

    ;; real card: shared split-description draw (game/cards_data.s's
    ;; gc_draw_card_desc — also used by combat.s's hand selection, and
    ;; meant for the future market screen)
grdd_card:
    ld hl, #reward_card_ids
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; raw card id (may carry CARD_UPGRADED_BIT)
    ld b, #REWARD_DESC_Y
    ld c, #6                        ;; was 2, +4 bytes (8px) per user
                                     ;; direction
    jp gc_draw_card_desc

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
    call game_draw_generic_background
    jp game_map_render_all
