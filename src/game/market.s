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

.module game_market

.include "cpctelera.h.s"
.include "game/market.h.s"
.include "game/combat.h.s"      ;; S_CARDS_WIDTH/HEIGHT, S_ARROW_WIDTH/HEIGHT
.include "game/cards_data.h.s"  ;; CARD_ID_MASK
.include "game/reward.h.s"      ;; REWARD_POOL_START/REWARD_POOL_SIZE
.include "game/potions_data.h.s"  ;; POTIONS_COUNT/POTION_MARKET_PRICE
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

mkt_state::          .db 0
mkt_sel:              .db 0     ;; 0-3 card offers, MARKET_ITEM_POTION(4),
                                   ;; MARKET_ITEM_REMOVE(5), MARKET_ITEM_LEAVE(6)
mkt_input_locked:     .db 0

mkt_card_id:   .ds MARKET_OFFER_COUNT
mkt_card_sold: .ds MARKET_OFFER_COUNT
mkt_card_price: .ds MARKET_OFFER_COUNT

;; 5th (potion) offer slot — Task 7. Price is always POTION_MARKET_PRICE
;; (fixed, no rarity band like cards), so no mkt_potion_price array.
mkt_potion_id:         .db 0
mkt_potion_sold:       .db 0
mkt_potion_sprite_ptr: .dw 0
mkt_potion_name_ptr:   .dw 0

mkt_pick_idx:  .db 0     ;; grsi_/gcs_-style scratch for the distinct-pick loop
mkt_pick_candidate: .db 0

mkt_remove_price: .db 0  ;; current REMOVE CARD price, recomputed whenever
                           ;; shown (depends on run_market_removes)

mkt_msg_ptr:   .dw 0
mkt_msg_active: .db 0

;; MARKET_STATE_REMOVE_PICKER — same grid convention as rest.s's picker,
;; but the cursor value IS the run_deck index directly (no filtered list)
mkt_pick_cursor:      .db 0
mkt_pick_page:        .db 0
mkt_pick_page_start:  .db 0
mkt_pick_total_pages: .db 0
mkt_pick_cursor_local: .db 0
mkt_pick_old_page:    .db 0
mkt_pick_grid_i:      .db 0
mkt_pick_tmp_x:       .db 0
mkt_pick_tmp_y:       .db 0
mkt_pick_box_pattern: .db 0
mkt_pick_box_x:       .db 0
mkt_pick_box_y:       .db 0
mkt_pick_box_valid:   .db 0
mkt_pick_card_id:     .db 0
mkt_cost_digit:       .db 0
mkt_arrow_last_x:     .db 0xFF  ;; last-drawn selection-arrow position —
mkt_arrow_last_y:     .db 0     ;; 0xFF in x = nothing drawn yet, see
                                 ;; mkt_draw_arrow

mkt_s_title:   .asciz "MARKET"
mkt_s_remove:  .asciz "REMOVE CARD"
mkt_s_leave:   .asciz "LEAVE"
mkt_s_sold:    .asciz "SOLD"
mkt_s_gold_suffix: .db "G", 0
mkt_s_hint_browse: .asciz "SPACE: BUY/USE"
mkt_s_hint_picker: .asciz "SPACE: REMOVE  ESC: BACK"
mkt_s_msg_no_gold: .asciz "NOT ENOUGH GOLD"
mkt_s_msg_sold:    .asciz "ALREADY SOLD"
mkt_s_msg_too_small: .asciz "DECK TOO SMALL"
mkt_s_msg_inventory_full: .asciz "INVENTORY FULL"
mkt_price_buf: .ds 4
mkt_s_page_prefix: .asciz "PAGE "
mkt_s_page_slash:  .asciz "/"
mkt_page_buf: .ds 12

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_market_start
;;
;;  Entry point for NODE_MARKET — app.s's gau_map routes here directly.
;;  Picks MARKET_OFFER_COUNT distinct random card ids (same distinct-pick
;;  loop as reward.s), prices them by rarity band, computes the row-2
;;  label x positions, and draws MARKET_STATE_BROWSE. Sets _app_state=7;
;;  app.s dispatches to game_market_update from there.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_market_start::
    ld a, #7
    ld (_app_state), a

    xor a
    ld (mkt_pick_idx), a
mms_pick_loop:
    ld a, #(REWARD_POOL_SIZE-1)
    call sys_util_get_random_number
    add a, #REWARD_POOL_START
    ld (mkt_pick_candidate), a

    ld b, #0
    ld hl, #mkt_card_id
mms_check_loop:
    ld a, (mkt_pick_idx)
    cp b
    jr z, mms_check_ok
    ld a, (hl)
    ld c, a
    ld a, (mkt_pick_candidate)
    cp c
    jr z, mms_pick_loop            ;; duplicate: retry
    inc hl
    inc b
    jr mms_check_loop
mms_check_ok:
    ld a, (mkt_pick_idx)
    ld hl, #mkt_card_id
    ld e, a
    ld d, #0
    add hl, de
    ld a, (mkt_pick_candidate)
    ld (hl), a

    ;; price by rarity band (game/cards_data.h.s: 3-16 common, 17-24
    ;; uncommon, 25-27 rare)
    ld c, #MARKET_PRICE_COMMON
    cp #17
    jr c, mms_price_set
    ld c, #MARKET_PRICE_UNCOMMON
    cp #25
    jr c, mms_price_set
    ld c, #MARKET_PRICE_RARE
mms_price_set:
    ld a, (mkt_pick_idx)
    ld hl, #mkt_card_price
    ld e, a
    ld d, #0
    add hl, de
    ld a, c
    ld (hl), a

    ld a, (mkt_pick_idx)
    ld hl, #mkt_card_sold
    ld e, a
    ld d, #0
    add hl, de
    xor a
    ld (hl), a

    ld a, (mkt_pick_idx)
    inc a
    ld (mkt_pick_idx), a
    cp #MARKET_OFFER_COUNT
    jr nz, mms_pick_loop

    ;; 5th offer: one random potion id, fixed price (Task 7) — no
    ;; distinct-pick loop needed, only one potion slot exists.
    ld a, #(POTIONS_COUNT-1)
    call sys_util_get_random_number
    ld (mkt_potion_id), a
    xor a
    ld (mkt_potion_sold), a

    ld (mkt_sel), a
    ld (mkt_input_locked), a
    ld (mkt_msg_active), a
    ld a, #MARKET_STATE_BROWSE
    ld (mkt_state), a

    jp mkt_draw_all

;;-----------------------------------------------------------------
;; mkt_str_width (internal)
;;   Input: HL = asciz string pointer
;;   Output: A = width in bytes (length*2, mode 0 FONT_WIDTH convention)
;;   Modified: AF
mkt_str_width:
    call sys_text_str_length
    add a, a
    ret

;;-----------------------------------------------------------------
;; mkt_item_x (internal)
;;   Input: A = item index (0..MARKET_ITEM_COUNT-1)
;;   Output: C = x (bytes) the arrow points at for this item — row 1 is
;;   cards 0..MARKET_OFFER_COUNT-1 PLUS the potion slot (index
;;   MARKET_ITEM_POTION, MARKET_ROW1_COUNT-1) sharing the same multiply-by-
;;   MARKET_CARD_SPACING placement; for row-2 items this is the fixed
;;   arrow column (MARKET_OPTION_ARROW_X0/X1), NOT the label's own x
;;   (labels are centred within their column separately, see mkt_draw_row2)
;;   Modified: AF, BC
mkt_item_x:
    cp #MARKET_ROW1_COUNT
    jr nc, mix_row2
    ld b, a
    ld a, #MARKET_CARD_SPACING
    ;; a*b via repeated add — MARKET_ROW1_COUNT is tiny (5, 4 cards + 1
    ;; potion), not worth sys_util_h_times_e's setup cost here
    ld c, #0
mix_mul_loop:
    ld e, a
    xor a
    or b
    jr z, mix_mul_done
    ld a, c
    add a, e
    ld c, a
    dec b
    ld a, e
    jr mix_mul_loop
mix_mul_done:
    ld a, c
    add a, #MARKET_CARD_X0
    ld c, a
    ret
mix_row2:
    cp #MARKET_ITEM_REMOVE
    jr nz, mix_leave
    ld c, #MARKET_OPTION_ARROW_X0
    ret
mix_leave:
    ld c, #MARKET_OPTION_ARROW_X1
    ret

;;-----------------------------------------------------------------
;; mkt_recompute_remove_price (internal)
;;   mkt_remove_price = MARKET_REMOVE_BASE + MARKET_REMOVE_STEP *
;;   min(run_market_removes, 10) — capped so a very long run can't overflow
;;   a byte (40 + 20*10 = 240, still fits).
;;   Modified: AF, BC
mkt_recompute_remove_price:
    ld a, (run_market_removes)
    cp #11
    jr c, mrrp_use
    ld a, #10
mrrp_use:
    ld b, a
    ld a, #MARKET_REMOVE_BASE
mrrp_loop:
    ld c, a
    xor a
    or b
    jr z, mrrp_done
    ld a, c
    add a, #MARKET_REMOVE_STEP
    dec b
    jr mrrp_loop
mrrp_done:
    ld a, c
    ld (mkt_remove_price), a
    ret

;;-----------------------------------------------------------------
;; mkt_draw_offer_slot (internal)
;;   Input: A = offer index (0..MARKET_OFFER_COUNT-1)
;;   Draws the card art (unless sold) and the price/"SOLD" line under it.
;;   The index is stashed in mkt_pick_grid_i (scratch, unused while the
;;   picker isn't active) so every step below can re-read it instead of
;;   juggling it through AF across the intervening calls.
;;   Modified: AF, BC, DE, HL
mkt_draw_offer_slot:
    ld (mkt_pick_grid_i), a
    call mkt_item_x                 ;; c = x
    ld a, c
    ld (mkt_pick_tmp_x), a

    ld a, (mkt_pick_grid_i)
    ld hl, #mkt_card_sold
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    or a
    jp nz, mdos_sold

    ld a, (mkt_pick_grid_i)
    ld hl, #mkt_card_id
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (mkt_pick_card_id), a

    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #MARKET_CARD_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (mkt_pick_card_id)
    call gc_draw_card

    ;; cost badge, top-left corner — gc_draw_card only draws the base
    ;; sprite + upgrade overlay, never the cost digit; every OTHER
    ;; gc_draw_card caller (combat.s's hand, reward.s's offer row) draws
    ;; its own cost badge right after — market's was simply missing
    ;; (user-reported: "las cartas no tienen coste"). Market offers are
    ;; never upgraded (mkt_card_id holds plain ids, never CARD_UPGRADED_
    ;; BIT-set), so always white (pen 15), no yellow-upgraded branch
    ;; needed here unlike reward.s's version.
    ld a, (mkt_pick_card_id)
    and #CARD_ID_MASK
    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (mkt_cost_digit), a
    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #(MARKET_CARD_Y+2)
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #15                       ;; pen 15 = Bright White (PALETTE0)
    ld a, (mkt_cost_digit)
    call sys_text_draw_small_char_number

    ;; price line, "nnG"
    ld a, (mkt_pick_grid_i)
    ld hl, #mkt_card_price
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld de, #mkt_price_buf
    call gc_num2asc
    ld a, #'G'
    ld (de), a
    inc de
    xor a
    ld (de), a

    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #MARKET_PRICE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl

    ;; pick colour: yellow if affordable, bright red if not
    ld a, (mkt_pick_grid_i)
    ld hl, #mkt_card_price
    ld b, #0
    ld c, a
    add hl, bc
    ld a, (hl)              ;; a = price
    ld c, a                ;; c = price
    ld hl, (run_gold)
    ld b, #0
    ld a, l
    sub c
    ld a, h
    sbc a, b
    jr nc, mdos_affordable
    ld c, #MARKET_PRICE_PEN_LOCKED
    jr mdos_draw_price
mdos_affordable:
    ld c, #MARKET_PRICE_PEN
mdos_draw_price:
    ld hl, #mkt_price_buf
    jp sys_text_draw_string
mdos_sold:
    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #MARKET_PRICE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #mkt_s_sold
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_draw_potion_slot (internal)
;;   Draws mkt_potion_id's icon (unless sold) and the fixed
;;   POTION_MARKET_PRICE/"SOLD" line under it — the 5th row-1 offer slot
;;   (Task 7). Same overall shape as mkt_draw_offer_slot, simplified: no
;;   cost badge (potions have no energy cost, only a gold price) and no
;;   per-offer price array (the price is the same constant every visit).
;;   Icon sprite pointer computed the same way as game/ui.s's gdps_draw /
;;   game/inventory.s's inv_draw_one_icon: id * frame-size + _s_potions_0.
;;   Modified: AF, BC, DE, HL
mkt_draw_potion_slot:
    ld a, #MARKET_ITEM_POTION
    call mkt_item_x                 ;; c = x
    ld a, c
    ld (mkt_pick_tmp_x), a

    ld a, (mkt_potion_sold)
    or a
    jp nz, mdps_sold

    ld a, (mkt_potion_id)
    ld h, a
    ld e, #(S_POTIONS_WIDTH*S_POTIONS_HEIGHT)
    call sys_util_h_times_e         ;; hl = potion_id * frame_bytes
    ld de, #_s_potions_0
    add hl, de                      ;; hl = sprite pointer for this frame
    ld (mkt_potion_sprite_ptr), hl

    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #MARKET_CARD_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl

    ld hl, (mkt_potion_sprite_ptr)
    ld c, #S_POTIONS_WIDTH
    ld b, #S_POTIONS_HEIGHT
    call cpct_drawSprite_asm

    ;; price line, "25G" (POTION_MARKET_PRICE is a fixed constant, unlike
    ;; a card's per-offer mkt_card_price)
    ld a, #POTION_MARKET_PRICE
    ld de, #mkt_price_buf
    call gc_num2asc
    ld a, #'G'
    ld (de), a
    inc de
    xor a
    ld (de), a

    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #MARKET_PRICE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl

    ;; pick colour: yellow if affordable, bright red if not — same
    ;; convention as mkt_draw_offer_slot, price is just a compile-time
    ;; constant here instead of an array lookup
    ld hl, (run_gold)
    ld a, l
    sub #POTION_MARKET_PRICE
    ld a, h
    sbc a, #0
    jr nc, mdps_affordable
    ld c, #MARKET_PRICE_PEN_LOCKED
    jr mdps_draw_price
mdps_affordable:
    ld c, #MARKET_PRICE_PEN
mdps_draw_price:
    ld hl, #mkt_price_buf
    jp sys_text_draw_string
mdps_sold:
    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld b, #MARKET_PRICE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #mkt_s_sold
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_draw_row2 (internal)
;;   Draws "REMOVE CARD"/"LEAVE" centred in their own fixed column
;;   (MARKET_OPTION_COL0_X/COL1_X — same two-column layout as rest.s's
;;   HEAL/UPGRADE CARD), then the matching icon (market.png) below each
;;   label: frame 1 (remove-card icon) under REMOVE CARD, frame 0
;;   (exit icon) under LEAVE.
;;   Modified: AF, BC, DE, HL
mkt_draw_row2:
    ld hl, #mkt_s_remove
    call mkt_str_width
    ld b, a
    ld a, #MARKET_OPTION_COL_W
    sub b
    srl a
    add a, #MARKET_OPTION_COL0_X
    ld c, a
    ld b, #MARKET_ROW2_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #mkt_s_remove
    ld c, #0
    call sys_text_draw_string

    ld hl, #mkt_s_leave
    call mkt_str_width
    ld b, a
    ld a, #MARKET_OPTION_COL_W
    sub b
    srl a
    add a, #MARKET_OPTION_COL1_X
    ld c, a
    ld b, #MARKET_ROW2_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #mkt_s_leave
    ld c, #0
    call sys_text_draw_string

    ;; Unpack both market icons into _scratch_buf: frame 0 at +0,
    ;; frame 1 at + one frame's byte size. See src/sys/compression.h.s.
    ld hl, #_market_pack_end
    ld de, #(S_MARKET_WIDTH * S_MARKET_HEIGHT * 2)
    call sys_compression_unpack

    cpctm_screenPtr_asm de, 0xC000, MARKET_OPTION_IMG_X0, MARKET_OPTION_IMG_Y
    ld hl, #_scratch_buf + (S_MARKET_WIDTH * S_MARKET_HEIGHT)   ;; frame 1
    ld c, #S_MARKET_WIDTH
    ld b, #S_MARKET_HEIGHT
    call cpct_drawSprite_asm

    cpctm_screenPtr_asm de, 0xC000, MARKET_OPTION_IMG_X1, MARKET_OPTION_IMG_Y
    ld hl, #_scratch_buf                                        ;; frame 0
    ld c, #S_MARKET_WIDTH
    ld b, #S_MARKET_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; mkt_draw_arrow (internal)
;;   Erases the arrow's own last-drawn position (tight box, exactly its
;;   footprint — mkt_arrow_last_x/y) ONLY, then redraws it above whichever
;;   item mkt_sel points at. Was: unconditionally erase BOTH whole arrow
;;   rows every call, "cheap, avoids tracking which row it was on" — but
;;   MARKET_ARROW_ROW2_Y's span (109-126) overlaps MARKET_DESC_Y's
;;   (104-113), so that blanket erase clipped whatever else sits in
;;   either row's Y band regardless of where the arrow was actually going
;;   (user-reported both directions: desc clipping the arrow, then, after
;;   the fix that swapped draw order, the arrow's own blanket erase
;;   clipping desc instead). A tight per-arrow erase, only touching its
;;   own previous S_ARROW_WIDTH x S_ARROW_HEIGHT box, can't clip anything
;;   else — per user direction.
;;   Modified: AF, BC, DE, HL
mkt_draw_arrow:
    ld a, (mkt_arrow_last_x)
    cp #0xFF                        ;; sentinel: nothing drawn yet (fresh
    jr z, mda_no_old_erase           ;; full redraw just reset this)
    ld c, a
    ld a, (mkt_arrow_last_y)
    ld b, a
    ld d, #S_ARROW_HEIGHT
    ld e, #S_ARROW_WIDTH
    call gc_erase_row
mda_no_old_erase:
    ld a, (mkt_sel)
    push af
    call mkt_item_x                 ;; c = x
    pop af
    cp #MARKET_ROW1_COUNT
    jr nc, mda_row2
    ld b, #MARKET_ARROW_ROW1_Y
    jr mda_have_y
mda_row2:
    ld b, #MARKET_ARROW_ROW2_Y
mda_have_y:
    ld a, c
    ld (mkt_arrow_last_x), a
    ld a, b
    ld (mkt_arrow_last_y), a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; mkt_draw_desc (internal)
;;   Shows the currently-selected card's "NAME: effect" (mkt_sel<4 and not
;;   sold), the currently-selected potion's plain name (mkt_sel==
;;   MARKET_ITEM_POTION and not sold — potions have no "effect" text, just
;;   gc_potion_name), or blanks the line otherwise (REMOVE/LEAVE/a sold
;;   slot don't have a description).
;;   Modified: AF, BC, DE, HL
mkt_draw_desc:
    ld b, #MARKET_DESC_Y
    ld c, #MARKET_CARD_X0           ;; aligned with card 0's own x,
                                     ;; per user direction (was a plain
                                     ;; byte offset before)
    ld d, #9
    ld e, #58                       ;; longest description string is 29
                                     ;; chars (PRECISE SLASH:...VUL,
                                     ;; game/cards_data.s) * FONT_WIDTH(2) —
                                     ;; was c=0 e=80 (whole screen row)
    call gc_erase_row

    ld a, (mkt_sel)
    cp #MARKET_ITEM_POTION
    jp z, mdd_potion
    cp #MARKET_OFFER_COUNT
    ret nc                          ;; row 2 (potion already handled above,
                                     ;; so anything still >=MARKET_OFFER_
                                     ;; COUNT here is REMOVE/LEAVE)

    ld hl, #mkt_card_sold
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    or a
    ret nz

    ld a, (mkt_sel)
    ld hl, #mkt_card_id
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld b, #MARKET_DESC_Y
    ld c, #MARKET_CARD_X0           ;; aligned with card 0's own x
    jp gc_draw_card_desc
mdd_potion:
    ld a, (mkt_potion_sold)
    or a
    ret nz

    ld a, (mkt_potion_id)
    add a, a                        ;; word index into gc_potion_name
    ld hl, #gc_potion_name
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a                         ;; hl = potion name string ptr
    ld (mkt_potion_name_ptr), hl

    ld b, #MARKET_DESC_Y
    ld c, #MARKET_CARD_X0           ;; aligned with card 0's own x
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (mkt_potion_name_ptr)
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_clear_msg (internal)
;;   Modified: AF, BC, DE, HL
mkt_clear_msg:
    xor a
    ld (mkt_msg_active), a
    ld b, #MARKET_MSG_Y
    ld c, #MARKET_CARD_X0           ;; matches the message text's own x
                                     ;; below (and mkt_draw_desc's,
                                     ;; MARKET_MSG_Y now equals MARKET_
                                     ;; DESC_Y) -- aligned with card 0's x
    ld d, #9
    ld e, #58                       ;; matches mkt_draw_desc's own erase
                                     ;; width, not just the message's own
                                     ;; text — the two rows now share the
                                     ;; same Y, so this erase must cover
                                     ;; whatever a longer card description
                                     ;; may have left behind too, not just
                                     ;; "NOT ENOUGH GOLD"'s own 16 chars.
                                     ;; Was c=0 e=80 (whole screen row)
    jp gc_erase_row

;;-----------------------------------------------------------------
;; mkt_show_msg (internal)
;;   Input: HL = asciz string pointer
;;   Modified: AF, BC, DE, HL
mkt_show_msg:
    ld (mkt_msg_ptr), hl
    ld a, #1
    ld (mkt_msg_active), a
    ld b, #MARKET_MSG_Y
    ld c, #MARKET_CARD_X0           ;; same alignment as mkt_clear_msg above
    ld d, #9
    ld e, #58                       ;; matches mkt_draw_desc's own erase
                                     ;; width, not just the message's own
                                     ;; text — the two rows now share the
                                     ;; same Y, so this erase must cover
                                     ;; whatever a longer card description
                                     ;; may have left behind too, not just
                                     ;; "NOT ENOUGH GOLD"'s own 16 chars.
                                     ;; Was c=0 e=80 (whole screen row)
    call gc_erase_row
    cpctm_screenPtr_asm de, 0xC000, MARKET_CARD_X0, MARKET_MSG_Y   ;; must
                                     ;; match the erase above and desc's own x
    ld hl, (mkt_msg_ptr)
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_draw_hint (internal)
;;   Modified: AF, BC, DE, HL
mkt_draw_hint:
    cpctm_screenPtr_asm de, 0xC000, 4, MARKET_HINT_Y   ;; x was 2, +2 bytes
                                     ;; (4px) per user direction
                                     ;; (MARKET_HINT_Y itself also -2px, see
                                     ;; market.h.s)
    ld hl, #mkt_s_hint_browse
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_draw_all (internal)
;;   Full MARKET_STATE_BROWSE redraw: clear, topbar, title, the 4 offer
;;   slots, row 2, the arrow, the description, and the hint.
;;   Modified: AF, BC, DE, HL
mkt_draw_all:
    ld a, #0xFF
    ld (mkt_arrow_last_x), a    ;; 0xFF = "nothing drawn yet" -- fresh
                                 ;; full redraw, mkt_draw_arrow below must
                                 ;; not try to erase a stale/garbage
                                 ;; position left over from a previous
                                 ;; screen or a previous market visit
    call game_draw_generic_background
    call game_draw_band_background     ;; per user direction, same as
                                        ;; game/reward.s (BAND_Y=176..184,
                                        ;; game/combat.h.s) — MARKET_MSG_Y
                                        ;; and MARKET_PICK_DESC_Y were
                                        ;; retuned to clear it, see their
                                        ;; own comments in market.h.s
    call game_combat_draw_topbar

    ld hl, #mkt_s_title
    call mkt_str_width
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #MARKET_TITLE_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #mkt_s_title
    ld c, #MARKET_TITLE_PEN
    call sys_text_draw_string

    xor a
mda_slot_loop:
    push af
    call mkt_draw_offer_slot
    pop af
    inc a
    cp #MARKET_OFFER_COUNT
    jr nz, mda_slot_loop

    call mkt_draw_potion_slot
    call mkt_draw_row2
    call mkt_draw_desc              ;; desc BEFORE arrow -- desc's own
                                     ;; erase (MARKET_DESC_Y=104..113)
                                     ;; overlaps MARKET_ARROW_ROW2_Y's span
                                     ;; (109..126), so if arrow drew first
                                     ;; this erase clipped its top few px
                                     ;; whenever the arrow was on REMOVE/
                                     ;; LEAVE (user-reported: "le falta un
                                     ;; trozo"). Arrow must be the LAST
                                     ;; draw so nothing runs over it after.
    call mkt_draw_arrow
    xor a
    ld (mkt_msg_active), a
    jp mkt_draw_hint

;;-----------------------------------------------------------------
;;
;; game_market_update
;;
;;  Called every frame while _app_state==7 (app.s). Dispatches on
;;  mkt_state to the matching sub-screen's input handler.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_market_update::
    ld a, (mkt_state)
    cp #MARKET_STATE_BROWSE
    jp z, mkt_update_browse
    jp mkt_update_picker

;;-----------------------------------------------------------------
;; mkt_update_browse (internal)
;;   Left/Right moves mkt_sel across all MARKET_ITEM_COUNT items (no
;;   wrap), Space activates the current one. Debounced (mkt_input_locked),
;;   same pattern as rest.s/event.s.
mkt_update_browse:
    ld hl, #Key_I
    call cpct_isKeyPressed_asm
    or a
    jr z, mub_no_inventory
    call game_inventory_open
    ret
mub_no_inventory:
    ld a, (mkt_input_locked)
    or a
    jr z, mub_dispatch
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
    xor a
    ld (mkt_input_locked), a
    ret
mub_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, mub_right
    ld a, (mkt_sel)
    or a
    jr z, mub_locked
    dec a
    ld (mkt_sel), a
    call mkt_clear_msg
    call mkt_draw_desc              ;; desc BEFORE arrow -- desc's own
                                     ;; erase (MARKET_DESC_Y=104..113)
                                     ;; overlaps MARKET_ARROW_ROW2_Y's span
                                     ;; (109..126), so if arrow drew first
                                     ;; this erase clipped its top few px
                                     ;; whenever the arrow was on REMOVE/
                                     ;; LEAVE (user-reported: "le falta un
                                     ;; trozo"). Arrow must be the LAST
                                     ;; draw so nothing runs over it after.
    call mkt_draw_arrow
    jr mub_locked
mub_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jp z, mub_down
    ld a, (mkt_sel)
    cp #(MARKET_ITEM_COUNT-1)
    jr z, mub_locked
    inc a
    ld (mkt_sel), a
    call mkt_clear_msg
    call mkt_draw_desc
    call mkt_draw_arrow
mub_locked:
    ld a, #1
    ld (mkt_input_locked), a
    ret

;; mub_down / mub_up (internal) -- Down/Up jump straight between the card
;; row and the icon row, per user direction, instead of only being
;; reachable by cycling Left/Right one item at a time. Down from any row-1
;; item (sel 0-4, cards 0-3 + potion 4) goes to whichever icon sits under
;; its half of the row — the cp #2 split still lines up with the column
;; midpoint now that the potion (index 4, x=65) sits on the LEAVE side
;; too: 0,1 -> REMOVE (x=9,23, left of the x=40 column split), 2,3,4 ->
;; LEAVE (x=37,51,65, right of it). Up from an icon goes back to the
;; first card of that same half (REMOVE -> card 0, LEAVE -> card 2).
;; No-op (falls through) if already on the row the key would move to.
mub_down:
    ld hl, #Key_CursorDown
    call cpct_isKeyPressed_asm
    or a
    jr z, mub_up
    ld a, (mkt_sel)
    cp #MARKET_ROW1_COUNT
    jr nc, mub_locked                ;; already on row 2: no-op
    cp #2
    ld a, #MARKET_ITEM_REMOVE
    jr c, mub_row_move
    ld a, #MARKET_ITEM_LEAVE
    jr mub_row_move
mub_up:
    ld hl, #Key_CursorUp
    call cpct_isKeyPressed_asm
    or a
    jr z, mub_space
    ld a, (mkt_sel)
    cp #MARKET_ROW1_COUNT
    jr c, mub_locked                  ;; already on row 1: no-op
    cp #MARKET_ITEM_LEAVE
    ld a, #0
    jr nz, mub_row_move
    ld a, #2
mub_row_move:
    ld (mkt_sel), a
    call mkt_clear_msg
    call mkt_draw_desc
    call mkt_draw_arrow
    jr mub_locked
mub_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (mkt_input_locked), a

    ld a, (mkt_sel)
    cp #MARKET_ITEM_REMOVE
    jr z, mub_do_remove
    cp #MARKET_ITEM_LEAVE
    jr z, mub_do_leave
    cp #MARKET_ITEM_POTION
    jp z, mkt_buy_potion
    jp mkt_buy_card
mub_do_remove:
    jp mkt_enter_remove_picker
mub_do_leave:
    jp mkt_leave

;;-----------------------------------------------------------------
;; mkt_buy_potion (internal)
;;   mkt_sel == MARKET_ITEM_POTION: buys the potion offer if affordable
;;   and not already sold. Mirrors mkt_buy_card's exact structure (sold-
;;   check, gold-check, deduct, mark sold) per Task 7's brief, except the
;;   inventory-full case (game_run_add_potion returns carry set when
;;   run_potions' 3 slots are all full): shows mkt_s_msg_inventory_full
;;   and does NOT deduct gold or mark the offer sold — checked BEFORE any
;;   gold is spent, unlike a card (which can never fail game_run_add_card
;;   the same way, since run_deck has no capacity limit).
;;   Modified: AF, BC, DE, HL
mkt_buy_potion:
    ld a, (mkt_potion_sold)
    or a
    jr z, mbp_check_gold
    ld hl, #mkt_s_msg_sold
    jp mkt_show_msg
mbp_check_gold:
    ld hl, (run_gold)
    ld b, #0
    ld a, l
    sub #POTION_MARKET_PRICE
    ld a, h
    sbc a, b
    jr nc, mbp_afford                ;; run_gold >= POTION_MARKET_PRICE
    ld hl, #mkt_s_msg_no_gold
    jp mkt_show_msg
mbp_afford:
    ld a, (mkt_potion_id)
    call game_run_add_potion         ;; carry set: inventory full, nothing
                                      ;; added -- must not spend gold/mark
                                      ;; sold below
    jr c, mbp_full

    ld a, #POTION_MARKET_PRICE
    neg                               ;; a = -price mod 256, carry set
    ld l, a
    sbc a, a                          ;; a = 0xFF (carry set, price!=0)
    ld h, a                           ;; hl = -POTION_MARKET_PRICE, sign-
                                       ;; extended to 16 bits
    call game_run_add_gold

    ld a, #1
    ld (mkt_potion_sold), a

    call game_combat_draw_topbar
    call mkt_draw_potion_slot
    call mkt_clear_msg
    jp mkt_draw_desc
mbp_full:
    ld hl, #mkt_s_msg_inventory_full
    jp mkt_show_msg

;;-----------------------------------------------------------------
;; mkt_buy_card (internal)
;;   mkt_sel (0..3): buys that offer if affordable and not already sold.
;;   Modified: AF, BC, DE, HL
mkt_buy_card:
    ld a, (mkt_sel)
    ld hl, #mkt_card_sold
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    or a
    jr z, mbc_check_gold
    ld hl, #mkt_s_msg_sold
    jp mkt_show_msg
mbc_check_gold:
    ld a, (mkt_sel)
    ld hl, #mkt_card_price
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld c, a                          ;; c = price
    ld hl, (run_gold)
    ld b, #0
    ld a, l
    sub c
    ld a, h
    sbc a, b
    jr nc, mbc_afford                ;; run_gold >= price
    ld hl, #mkt_s_msg_no_gold
    jp mkt_show_msg
mbc_afford:
    ld a, (mkt_sel)
    ld hl, #mkt_card_price
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                       ;; a = price (0-75)
    neg                               ;; a = -price mod 256, carry set iff price!=0
    ld l, a
    sbc a, a                          ;; a = 0xFF if carry (price!=0), else 0x00
    ld h, a                           ;; hl = -price, sign-extended to 16 bits
    call game_run_add_gold

    ld a, (mkt_sel)
    ld hl, #mkt_card_id
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    call game_run_add_card

    ld a, (mkt_sel)
    ld hl, #mkt_card_sold
    ld e, a
    ld d, #0
    add hl, de
    ld a, #1
    ld (hl), a

    call game_combat_draw_topbar
    ld a, (mkt_sel)
    call mkt_draw_offer_slot
    call mkt_clear_msg
    jp mkt_draw_desc

;;-----------------------------------------------------------------
;; mkt_leave (internal)
;;   Confirms the node and returns to the map, same convention as
;;   node_placeholder/rest/event/chest.
;;   Modified: AF, BC, DE, HL
mkt_leave:
    call game_map_confirm_move
    call game_map_mark_visited
    xor a
    ld (_app_state), a
    call game_draw_generic_background
    jp game_map_render_all

;;-----------------------------------------------------------------
;; mkt_enter_remove_picker (internal)
;;   Guards (deck too small / can't afford) then switches to
;;   MARKET_STATE_REMOVE_PICKER.
;;   Modified: AF, BC, DE, HL
mkt_enter_remove_picker:
    ld a, (run_deck_count)
    cp #2
    jr nc, merp_check_gold
    ld hl, #mkt_s_msg_too_small
    jp mkt_show_msg
merp_check_gold:
    call mkt_recompute_remove_price
    ld hl, (run_gold)
    ld a, (mkt_remove_price)
    ld c, a
    ld b, #0
    ld a, l
    sub c
    ld a, h
    sbc a, b
    jr nc, merp_ok
    ld hl, #mkt_s_msg_no_gold
    jp mkt_show_msg
merp_ok:
    xor a
    ld (mkt_pick_cursor), a
    ld a, #MARKET_STATE_REMOVE_PICKER
    ld (mkt_state), a
    call game_draw_generic_background
    call game_draw_band_background     ;; see mkt_draw_all's comment
    call game_combat_draw_topbar
    jp mkt_draw_picker

;;-----------------------------------------------------------------
;; mkt_calc_page (internal)
;;   Same technique as rest.s's rest_calc_page, but against run_deck_count
;;   directly (no filtered indirection list — every run_deck index is a
;;   valid removal candidate).
;;   Modified: AF, BC, DE, HL
mkt_calc_page:
    ld a, (mkt_pick_cursor)
    ld b, #0
mcp_loop:
    cp #MARKET_PICK_PAGE_SIZE
    jr c, mcp_done
    sub #MARKET_PICK_PAGE_SIZE
    inc b
    jr mcp_loop
mcp_done:
    ld (mkt_pick_cursor_local), a
    ld a, b
    ld (mkt_pick_page), a
    ld h, #MARKET_PICK_PAGE_SIZE
    ld e, a
    call sys_util_h_times_e
    ld a, l
    ld (mkt_pick_page_start), a

    ld a, (run_deck_count)
    ld b, #0
mcp_tp_loop:
    cp #MARKET_PICK_PAGE_SIZE
    jr c, mcp_tp_check
    sub #MARKET_PICK_PAGE_SIZE
    inc b
    jr mcp_tp_loop
mcp_tp_check:
    or a
    jr z, mcp_tp_store
    inc b
mcp_tp_store:
    ld a, b
    ld (mkt_pick_total_pages), a
    ret

;;-----------------------------------------------------------------
;; mkt_pick_row_col (internal)
;;   Input: A = index within a page (0..MARKET_PICK_PAGE_SIZE-1)
;;   Output: B = row, C = col
;;   Modified: AF, BC
mkt_pick_row_col:
    ld b, #0
mprc_loop:
    cp #MARKET_PICK_COLS
    jr c, mprc_done
    sub #MARKET_PICK_COLS
    inc b
    jr mprc_loop
mprc_done:
    ld c, a
    ret

;;-----------------------------------------------------------------
;; mkt_draw_page_label (internal)
;;   Modified: AF, BC, DE, HL
mkt_draw_page_label:
    ld hl, #mkt_s_page_prefix
    ld de, #mkt_page_buf
    call sys_text_str_copy
    ld a, (mkt_pick_page)
    inc a
    call gc_num2asc
    ld hl, #mkt_s_page_slash
    call sys_text_str_copy
    ld a, (mkt_pick_total_pages)
    call gc_num2asc
    xor a
    ld (de), a
    cpctm_screenPtr_asm de, 0xC000, MARKET_PICK_PAGE_LABEL_X, MARKET_PICK_PAGE_LABEL_Y
    ld hl, #mkt_page_buf
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_draw_picker (internal)
;;   Full redraw of the current picker page — same structure as rest.s's
;;   rest_draw_picker, but drawing run_deck[absolute_index] directly (no
;;   pick_list indirection).
;;   Modified: AF, BC, DE, HL
mkt_draw_picker:
    call mkt_calc_page

    ld b, #(MARKET_PICK_CARD_Y0-(MARKET_PICK_BOX_HPAD/2))
    ld c, #0
    ld d, #(MARKET_PICK_ROW_SPACING*(MARKET_PICK_ROWS_MAX-1)+S_CARDS_HEIGHT+MARKET_PICK_BOX_HPAD)
    ld e, #80
    call gc_erase_row

    xor a
    ld (mkt_pick_grid_i), a
mdp_grid_loop:
    ld a, (mkt_pick_page_start)
    ld b, a
    ld a, (mkt_pick_grid_i)
    cp #MARKET_PICK_PAGE_SIZE
    jp nc, mdp_grid_done
    add a, b                        ;; a = absolute run_deck index
    ld hl, #run_deck_count
    cp (hl)
    jp nc, mdp_grid_done

    push af
    ld a, (mkt_pick_grid_i)
    call mkt_pick_row_col
    push bc
    ld a, c
    ld h, #MARKET_PICK_COL_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MARKET_PICK_X0
    ld (mkt_pick_tmp_x), a
    pop bc
    push bc
    ld a, b
    ld h, #MARKET_PICK_ROW_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MARKET_PICK_CARD_Y0
    ld (mkt_pick_tmp_y), a
    pop bc

    pop af                          ;; absolute run_deck index
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; card id (may carry CARD_UPGRADED_BIT)
    ld (mkt_pick_card_id), a

    push af
    ld a, (mkt_pick_tmp_y)
    ld b, a
    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop af
    call gc_draw_card

    ld a, (mkt_pick_grid_i)
    inc a
    ld (mkt_pick_grid_i), a
    jp mdp_grid_loop
mdp_grid_done:

    ld b, #MARKET_PICK_PAGE_LABEL_Y
    ld c, #MARKET_PICK_PAGE_LABEL_X
    ld d, #9
    ld e, #20                       ;; "PAGE " (5) + up to 2-digit page +
                                     ;; "/" (1) + up to 2-digit total = 10
                                     ;; chars * FONT_WIDTH(2) — was 24
    call gc_erase_row
    ld a, (mkt_pick_total_pages)
    cp #1
    jr z, mdp_no_label
    call mkt_draw_page_label
mdp_no_label:

    xor a
    ld (mkt_pick_box_valid), a
    call mkt_pick_draw_box
    call mkt_pick_draw_desc

    cpctm_screenPtr_asm de, 0xC000, 2, MARKET_PICK_HINT_Y
    ld hl, #mkt_s_hint_picker
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;; mkt_pick_draw_box (internal)
;;   Same XOR-toggle selector as rest.s's rest_pick_draw_box.
;;   Modified: AF, BC, DE, HL
mkt_pick_draw_box:
    ld h, #8                        ;; pen 8 = firmware colour 24, bright
    ld l, #8                        ;; yellow — same as map.s's node selector
    call sys_render_pen_solid_byte
    ld a, l
    ld (mkt_pick_box_pattern), a

    ld a, (mkt_pick_cursor_local)
    call mkt_pick_row_col
    push bc
    ld a, c
    ld h, #MARKET_PICK_COL_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MARKET_PICK_X0
    sub #(MARKET_PICK_BOX_WPAD/2)
    ld (mkt_pick_tmp_x), a
    ld (mkt_pick_box_x), a
    pop bc
    push bc
    ld a, b
    ld h, #MARKET_PICK_ROW_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MARKET_PICK_CARD_Y0
    sub #(MARKET_PICK_BOX_HPAD/2)
    ld (mkt_pick_tmp_y), a
    ld (mkt_pick_box_y), a
    pop bc

    call mkt_pick_xor_box_at_tmp
    ld a, #1
    ld (mkt_pick_box_valid), a
    ret

;;-----------------------------------------------------------------
;; mkt_pick_erase_box (internal)
;;   Modified: AF, BC, DE, HL
mkt_pick_erase_box:
    ld a, (mkt_pick_box_valid)
    or a
    ret z
    ld a, (mkt_pick_box_x)
    ld (mkt_pick_tmp_x), a
    ld a, (mkt_pick_box_y)
    ld (mkt_pick_tmp_y), a
    jp mkt_pick_xor_box_at_tmp

;;-----------------------------------------------------------------
;; mkt_pick_xor_box_at_tmp (internal)
;;   Modified: AF, BC, DE, HL
mkt_pick_xor_box_at_tmp:
    ld a, (mkt_pick_tmp_y)
    ld b, a
    ld a, (mkt_pick_tmp_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #(S_CARDS_HEIGHT+MARKET_PICK_BOX_HPAD-1)
    ld c, #(S_CARDS_WIDTH+MARKET_PICK_BOX_WPAD)
    ld a, (mkt_pick_box_pattern)
    jp sys_render_draw_box_xor

;;-----------------------------------------------------------------
;; mkt_pick_draw_desc (internal)
;;   Modified: AF, BC, DE, HL
mkt_pick_draw_desc:
    ld b, #MARKET_PICK_DESC_Y
    ld c, #MARKET_CARD_X0           ;; aligned with card 0's own x, same
                                     ;; as mkt_draw_desc's identical change
    ld d, #9
    ld e, #58                       ;; same max-content figure as
                                     ;; mkt_draw_desc — was c=0 e=80
    call gc_erase_row

    ld a, (mkt_pick_cursor)
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld b, #MARKET_PICK_DESC_Y
    ld c, #MARKET_CARD_X0           ;; aligned with card 0's own x
    jp gc_draw_card_desc

;;-----------------------------------------------------------------
;; mkt_pick_move_cursor (internal)
;;   Input: A = new mkt_pick_cursor value
;;   Modified: AF, BC, DE, HL
mkt_pick_move_cursor:
    ld (mkt_pick_cursor), a
    ld a, (mkt_pick_page)
    ld (mkt_pick_old_page), a
    call mkt_calc_page
    ld a, (mkt_pick_page)
    ld hl, #mkt_pick_old_page
    cp (hl)
    jr nz, mpmc_full_regrid
    call mkt_pick_erase_box
    call mkt_pick_draw_box
    jp mkt_pick_draw_desc
mpmc_full_regrid:
    jp mkt_draw_picker

;;-----------------------------------------------------------------
;; mkt_update_picker (internal)
;;   Left/Right/Up/Down move the cursor (no wrap), Space removes the
;;   picked card (pays mkt_remove_price, game_run_remove_card, increments
;;   run_market_removes) and returns to MARKET_STATE_BROWSE, Esc cancels
;;   back to BROWSE without spending anything.
mkt_update_picker:
    ld a, (mkt_input_locked)
    or a
    jr z, mup_dispatch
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
    ld (mkt_input_locked), a
    ret
mup_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, mup_right
    ld a, (mkt_pick_cursor)
    or a
    jr z, mup_locked
    dec a
    call mkt_pick_move_cursor
    jr mup_locked
mup_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, mup_up
    ld a, (run_deck_count)
    dec a
    ld b, a
    ld a, (mkt_pick_cursor)
    cp b
    jr z, mup_locked
    inc a
    call mkt_pick_move_cursor
    jr mup_locked
mup_up:
    ld hl, #Key_CursorUp
    call cpct_isKeyPressed_asm
    or a
    jr z, mup_down
    ld a, (mkt_pick_cursor)
    cp #MARKET_PICK_COLS
    jr c, mup_locked
    sub #MARKET_PICK_COLS
    call mkt_pick_move_cursor
    jr mup_locked
mup_down:
    ld hl, #Key_CursorDown
    call cpct_isKeyPressed_asm
    or a
    jr z, mup_space
    ld a, (mkt_pick_cursor)
    add a, #MARKET_PICK_COLS
    ld hl, #run_deck_count
    cp (hl)
    jr nc, mup_locked
    call mkt_pick_move_cursor
mup_locked:
    ld a, #1
    ld (mkt_input_locked), a
    ret
mup_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    jr z, mup_esc
    ld a, #1
    ld (mkt_input_locked), a

    ld a, (mkt_remove_price)
    neg                               ;; a = -price mod 256, carry set iff price!=0
    ld l, a
    sbc a, a                          ;; a = 0xFF if carry (price!=0), else 0x00
    ld h, a                           ;; hl = -price, sign-extended to 16 bits
    call game_run_add_gold

    ld a, (run_market_removes)
    inc a
    ld (run_market_removes), a

    ld a, (mkt_pick_cursor)
    call game_run_remove_card

    xor a
    ld (mkt_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp mkt_draw_all
mup_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z
    ld a, #1
    ld (mkt_input_locked), a
    xor a
    ld (mkt_state), a
    call game_draw_generic_background
    call game_combat_draw_topbar
    jp mkt_draw_all
