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

;; game_ui — small resident UI helpers shared by every game/ screen.
;;
;; These used to live in game/combat.s and were called into by market/rest/
;; event/chest/reward, which made combat.s impossible to page out as an
;; overlay (see docs/superpowers/plans/decktower-*.md, "Fase 3"). They are
;; pure drawing/formatting utilities with no combat state, so they belong in
;; a standalone always-resident module. game_combat_draw_topbar and
;; gc_draw_card are heavier (they pull card art / a small-number renderer)
;; and move here in later steps.
;;
;; game layer, not sys/: gc_draw_card (coming) needs card constants from
;; game/cards_data.h.s, and "sys must not reference src/game" (CLAUDE.md).

.module game_ui

.include "cpctelera.h.s"
.include "globals.inc"
.include "game/combat.h.s"      ;; S_CARDS_WIDTH/HEIGHT
.include "game/cards_data.h.s"  ;; CARD_ID_MASK / CARD_UPGRADED_BIT / CARD_OVERLAY_FRAME
.include "game/ui.h.s"          ;; CARDS_BANK / S_CARDS_FRAME_BYTES
.include "game/potions_data.h.s"  ;; POTION_EMPTY

;;
;; Start of _DATA area
;;
.area _DATA

gc_erow_y:      .db 0
gc_erow_x:       .db 0
gc_erow_h:        .db 0
gc_erow_w:         .db 0
gc_erow_chunk:      .db 0

;; Top status bar — heart/coin/stairs/card icons (assets/topbar_icons.png)
;; each followed by small-digit-font numbers (gc_draw_small_number16),
;; replacing the old "GOLD:n LVL:n STEP:n/n DECK:n" text line. Scratch for
;; gc_draw_small_number16 — separate from gc_stat_* (gc_draw_status_icon's
;; own scratch) since a topbar redraw can happen while combat's per-actor
;; HUD redraw is also in progress (game_combat_draw_hud now calls this too).
gc_tb_x:       .db 0
gc_tb_y:       .db 0
gc_tb_pen:     .db 0
gc_tb_count:   .db 0
gc_tb_next_x:  .db 0
gc_tb_digits:  .ds 4    ;; thousands,hundreds,tens,units — see gc_draw_small_number16
gc_draw_card_flags: .db 0   ;; gc_draw_card's own id+flag byte, stashed across
                             ;; the base-sprite draw so the overlay check
                             ;; below survives cpct_drawSprite_asm clobbering A
gc_draw_card_dst:    .dw 0  ;; ditto for the destination address (DE gets
                             ;; clobbered by cpct_drawSprite_asm too)

gdps_slot_x:      .db 0
gdps_sprite_ptr:  .dw 0

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;; gc_erase_row (internal)
;;   Blacks out a B=y, C=x, D=height, E=width (bytes) rectangle, split into
;;   chunks of <=32 bytes. cpct_drawSolidBox_asm's width parameter MUST be
;;   in [1-64] — it self-modifies a 64-entry unrolled-copy jump table, so a
;;   width of 80 (a whole screen row) silently corrupts the draw instead of
;;   erasing it. This was the real cause of the "cards/text don't erase"
;;   bug (every full-width erase in this file used width=80).
;;   Modified: AF, BC, DE, HL
gc_erase_row::
    ld a, b
    ld (gc_erow_y), a
    ld a, c
    ld (gc_erow_x), a
    ld a, d
    ld (gc_erow_h), a
    ld a, e
    ld (gc_erow_w), a
gcer_loop:
    ld a, (gc_erow_w)
    or a
    ret z
    cp #32
    jr c, gcer_chunk_ok
    ld a, #32
gcer_chunk_ok:
    ld (gc_erow_chunk), a
    ld a, (gc_erow_y)
    ld b, a
    ld a, (gc_erow_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (gc_erow_h)
    ld b, a
    ld a, (gc_erow_chunk)
    ld c, a
    xor a
    call cpct_drawSolidBox_asm
    ld a, (gc_erow_x)
    ld hl, #gc_erow_chunk
    add a, (hl)
    ld (gc_erow_x), a
    ld a, (gc_erow_w)
    sub (hl)
    ld (gc_erow_w), a
    jr gcer_loop

;;-----------------------------------------------------------------
;; gc_num2asc (internal)
;;   Input:  A = value (0-99), DE = dest ptr
;;   Output: DE advanced past the written ASCII digit(s), not null-terminated
;;   Modified: AF, BC
gc_num2asc::
    cp #10
    jr c, gna_single
    ld b, #0
gna_tens_loop:
    cp #10
    jr c, gna_tens_done
    sub #10
    inc b
    jr gna_tens_loop
gna_tens_done:
    ld c, a                         ;; c = units
    ld a, b
    add a, #48
    ld (de), a
    inc de
    ld a, c
    add a, #48
    ld (de), a
    inc de
    ret
gna_single:
    add a, #48
    ld (de), a
    inc de
    ret

;;-----------------------------------------------------------------
;; gc_word2asc (internal)
;;   Like gc_num2asc but for a full 16-bit value (0-9999) — gc_num2asc is
;;   byte-only (correct for 0-99, garbage beyond that), and run_gold can
;;   exceed 99 within a few fights. No leading zeros (single "0" for 0).
;;   Input: HL = value, DE = dest. Output: DE advanced. Modified: AF, BC, HL
;;   Modified: AF, BC, HL
gc_word2asc::
    xor a
    ld (gw_started), a
    ld bc, #1000
    call gw_digit
    ld bc, #100
    call gw_digit
    ld bc, #10
    call gw_digit
    ld a, l                           ;; units — always written, even if 0
    add a, #48
    ld (de), a
    inc de
    ret

;; gw_digit (internal): extracts one digit for divisor BC from HL via
;; repeated subtraction, writes it to (DE) unless it's a leading zero.
;; Input: HL = remaining value, BC = divisor. Output: HL = remainder.
gw_digit:
    xor a
    ld (gw_count), a
gw_digit_loop:
    or a
    sbc hl, bc
    jr c, gw_digit_restore
    ld a, (gw_count)
    inc a
    ld (gw_count), a
    jr gw_digit_loop
gw_digit_restore:
    add hl, bc
    ld a, (gw_count)
    or a
    jr nz, gw_digit_write
    ld a, (gw_started)
    or a
    ret z                              ;; leading zero: skip silently
gw_digit_write:
    ld a, #1
    ld (gw_started), a
    ld a, (gw_count)
    add a, #48
    ld (de), a
    inc de
    ret
gw_started: .db 0
gw_count:   .db 0

;;-----------------------------------------------------------------
;;
;; gc_draw_card
;;
;;  Single draw path for card art, used everywhere a card sprite is shown
;;  (hand fan, reward screen) — draws the base sprite at DE, then the
;;  upgrade overlay (transparent frame CARD_OVERLAY_FRAME: yellow border +
;;  recoloured cost-badge patch, masked so only its non-transparent pixels
;;  land) on top if the id's CARD_UPGRADED_BIT is set. Centralising this one
;;  spot means the overlay never needs separate wiring per screen, and
;;  correctly rides along in the hand fan (drawn in the same z-order as the
;;  base card each card covers, so it gets hidden/shown exactly like the
;;  card art itself — see brainstorming notes, 2026-08-21).
;;  Input:  A = card id, bit 7 set if upgraded (CARD_UPGRADED_BIT)
;;          DE = destination screen address
;;  Output:
;;  Modified: AF, BC, DE, HL, IX
;;
gc_draw_card::
    ld (gc_draw_card_flags), a
    ld (gc_draw_card_dst), de

    ;; hl = id * S_CARDS_FRAME_BYTES  (id is 0..28, so <= 0x24C0)
    ld hl, #0
    ld de, #S_CARDS_FRAME_BYTES
    ld a, (gc_draw_card_flags)
    and #CARD_ID_MASK
    or a
    jr z, gdc_off_done
gdc_off_loop:
    add hl, de
    dec a
    jr nz, gdc_off_loop
gdc_off_done:
    ld de, #0x4000
    add hl, de                         ;; hl = 0x4000 + id*336 (in-bank address)

    ld de, #_card_buf
    ld bc, #S_CARDS_FRAME_BYTES
    ld a, #CARDS_BANK
    call sys_mem_copy_from_bank

    ld hl, #_card_buf
    ld de, (gc_draw_card_dst)          ;; DE was clobbered by sys_mem_copy_from_bank
    ld c, #S_CARDS_WIDTH
    ld b, #S_CARDS_HEIGHT
    call cpct_drawSprite_asm

    ld a, (gc_draw_card_flags)
    and #CARD_UPGRADED_BIT
    ret z                              ;; not upgraded: base sprite is all there is

    ld hl, #(0x4000 + S_CARDS_FRAME_BYTES*CARD_OVERLAY_FRAME)
    ld de, #_card_buf
    ld bc, #S_CARDS_FRAME_BYTES
    ld a, #CARDS_BANK
    call sys_mem_copy_from_bank
    ld bc, #_card_buf                  ;; bc = overlay sprite ptr (masked draw wants source in BC)
    ld de, (gc_draw_card_dst)
    ld__ixl #S_CARDS_WIDTH
    ld__ixh #S_CARDS_HEIGHT
    ld hl, #transparency_table
    jp cpct_drawSpriteMaskedAlignedTable_asm

;; Top status bar layout (assets/topbar_icons.png: 0=heart 1=coin 2=stairs
;; 3=card, user-authored order). Heart+coin sit left, tight against each
;; other; stairs and card are pinned at FIXED x so the gap between coin and
;; stairs stays reserved for a future potion display, per user direction —
;; only heart/coin/their numbers use a running cursor (gc_tb_x).
TOPBAR_Y            = 8    ;; icon top — nothing else lives above
                             ;; COMBAT_ARROW_Y (18). Was 2; bumped +4 so it
                             ;; clears the combat background tilemap's top
                             ;; frame row (assets/maps/combat.tmx row 0,
                             ;; 8px tall) instead of overlapping it; +2 more
                             ;; per user direction.
TOPBAR_NUM_Y         = 10   ;; small-digit font is 5px vs the icon's 8px —
                             ;; +2 roughly centres it against the icon
TOPBAR_ICON_NUM_GAP  = 1    ;; bytes, icon -> its own number
TOPBAR_SEG_GAP       = 8    ;; bytes, life segment -> coin icon
TOPBAR_LIFE_X        = 4    ;; bytes, heart icon left edge. Was 2; +2 bytes
                             ;; (4px) per user direction — gold (chained
                             ;; after life via gc_tb_x) moves with it.
TOPBAR_STAIRS_X      = 46   ;; fixed — reserves the coin..stairs gap for a
                             ;; future potion display (worst case life+gold
                             ;; both hit max digit width and still end
                             ;; around x=36, leaving a real gap)
TOPBAR_CARD_X        = 66
TOPBAR_PEN           = 15   ;; white, same convention as gc_draw_status_icon

;;-----------------------------------------------------------------
;; game_combat_draw_topbar
;;   Heart+life/maxlife, coin+gold, stairs+level/step, card+deck count —
;;   see the TOPBAR_* constants above for layout. Safe to call repeatedly
;;   (unlike the old text-buffer version this replaced): every field is
;;   drawn through gc_draw_small_number16 or gc_draw_status_icon's own
;;   opaque-icon/masked-digit pattern, both already erase-before-redraw.
;;   Modified: AF, BC, DE, HL
game_combat_draw_topbar::
    ld a, #TOPBAR_Y
    ld b, a
    ld c, #TOPBAR_LIFE_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #(_s_topbar_icons_0+TOPBAR_ICON_LIFE*S_TOPBAR_ICONS_WIDTH*S_TOPBAR_ICONS_HEIGHT)
    ld c, #S_TOPBAR_ICONS_WIDTH
    ld b, #S_TOPBAR_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld a, #(TOPBAR_LIFE_X+S_TOPBAR_ICONS_WIDTH+TOPBAR_ICON_NUM_GAP)
    ld c, a
    ld b, #TOPBAR_NUM_Y
    ld a, (pc_state+pc_life)
    ld l, a
    ld h, #0
    ld d, #TOPBAR_PEN
    ld e, #6                        ;; up to 3 digits (pc_life is a 1-byte
                                     ;; field, max 255)
    call gc_draw_small_number16     ;; c = x after the last digit

    ld b, #TOPBAR_NUM_Y
    ld a, #10                        ;; frame 10 = the new '/' character
                                      ;; added to assets/small_numbers.png
    call gc_tb_draw_glyph             ;; c = x + S_SMALL_NUMBERS_WIDTH already

    ld b, #TOPBAR_NUM_Y
    ld a, (pc_state+pc_max_life)
    ld l, a
    ld h, #0
    ld d, #TOPBAR_PEN
    ld e, #6                        ;; up to 3 digits (same field width as life)
    call gc_draw_small_number16

    ld a, c
    add a, #TOPBAR_SEG_GAP
    ld (gc_tb_x), a

    ld a, #TOPBAR_Y
    ld b, a
    ld a, (gc_tb_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #(_s_topbar_icons_0+TOPBAR_ICON_GOLD*S_TOPBAR_ICONS_WIDTH*S_TOPBAR_ICONS_HEIGHT)
    ld c, #S_TOPBAR_ICONS_WIDTH
    ld b, #S_TOPBAR_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld a, (gc_tb_x)
    add a, #(S_TOPBAR_ICONS_WIDTH+TOPBAR_ICON_NUM_GAP)
    ld c, a
    ld b, #TOPBAR_NUM_Y
    ld hl, (run_gold)
    ld d, #TOPBAR_PEN
    ld e, #8                        ;; up to 4 digits (run_gold is a 16-bit
                                     ;; field, genuinely can get that big)
    call gc_draw_small_number16

    ld a, #TOPBAR_STAIRS_X
    ld b, #TOPBAR_Y
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #(_s_topbar_icons_0+TOPBAR_ICON_STEP*S_TOPBAR_ICONS_WIDTH*S_TOPBAR_ICONS_HEIGHT)
    ld c, #S_TOPBAR_ICONS_WIDTH
    ld b, #S_TOPBAR_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld a, #(TOPBAR_STAIRS_X+S_TOPBAR_ICONS_WIDTH+TOPBAR_ICON_NUM_GAP)
    ld c, a
    ld b, #TOPBAR_NUM_Y
    ld a, (run_level)
    ld l, a
    ld h, #0
    ld d, #TOPBAR_PEN
    ld e, #2                        ;; 1 digit (run_level is 1-3, DESIGN.md)
    call gc_draw_small_number16

    ld b, #TOPBAR_NUM_Y
    ld a, #10                        ;; '/'
    call gc_tb_draw_glyph             ;; c = x + S_SMALL_NUMBERS_WIDTH already

    ld b, #TOPBAR_NUM_Y
    ;; game_map_cursor_step only advances on WIN (game_map_confirm_move,
    ;; called from app.s's gau_combat_over), not at combat entry — reading
    ;; it here showed the PREVIOUS fight's step for the whole current one
    ;; (user-reported bug). Mirror confirm_move's own step math instead,
    ;; without actually moving the cursor: not game_map_started yet -> step
    ;; 0 (first pick); otherwise cursor_step+1 (the step about to be won).
    ld a, (game_map_started)
    or a
    jr z, gdtb_step0
    ld a, (game_map_cursor_step)
    inc a
    jr gdtb_step_1based
gdtb_step0:
    xor a
gdtb_step_1based:
    inc a                              ;; 0-based internally, show 1-based
    ld l, a
    ld h, #0
    ld d, #TOPBAR_PEN
    ld e, #2                        ;; 1 digit (MAP_STEPS=7, shown 1-based)
    call gc_draw_small_number16

    ld a, #TOPBAR_CARD_X
    ld b, #TOPBAR_Y
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #(_s_topbar_icons_0+TOPBAR_ICON_DECK*S_TOPBAR_ICONS_WIDTH*S_TOPBAR_ICONS_HEIGHT)
    ld c, #S_TOPBAR_ICONS_WIDTH
    ld b, #S_TOPBAR_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld a, #(TOPBAR_CARD_X+S_TOPBAR_ICONS_WIDTH+TOPBAR_ICON_NUM_GAP)
    ld c, a
    ld b, #TOPBAR_NUM_Y
    ld a, (run_deck_count)
    ld l, a
    ld h, #0
    ld d, #TOPBAR_PEN
    ld e, #4                        ;; up to 2 digits (COMBAT_DECK_MAX=30) —
                                     ;; was the shared 8 (4-digit worst
                                     ;; case), too long for this field
    jp gc_draw_small_number16

;;-----------------------------------------------------------------
;; gc_draw_small_number16 (internal)
;;   Draws HL (0-9999) with the small-digit font, leading zeros suppressed
;;   (same convention as gc_word2asc), left to right from (C,B). Erases its
;;   own footprint first so a shrinking value never leaves a stale digit
;;   behind — E sets how much to erase, per caller's own realistic max
;;   (bytes = max digits * S_SMALL_NUMBERS_WIDTH(2)), not a blanket 4-digit
;;   worst case: a small field (e.g. deck count, max 2 digits) doesn't need
;;   the same erase width as a field that can genuinely hit 4 (gold).
;;   Input: HL = value, B = y, C = x, D = colour, E = erase width (bytes)
;;   Output: C = x just past the last digit drawn
;;   Modified: AF, BC, DE, HL
gc_draw_small_number16:
    push hl
    ld a, b
    ld (gc_tb_y), a
    ld a, c
    ld (gc_tb_x), a
    ld a, d
    ld (gc_tb_pen), a
    ld d, #S_SMALL_NUMBERS_HEIGHT
    call gc_erase_row
    pop hl

    ;; PHASE 1: extract all 4 digits into gc_tb_digits first, pure
    ;; arithmetic, no drawing — gdsn_count never calls anything that
    ;; touches HL, so the running remainder survives the whole chain. A
    ;; first version of this interleaved "extract one digit, draw it"
    ;; instead, and the draw step (cpct_getScreenPtr_asm +
    ;; sys_text_draw_small_char_number, both "Modified: ...HL...") clobbered
    ;; HL out from under the NEXT digit's extraction — real bug hit in
    ;; testing: the units digit ('0' in "50") silently vanished, since by
    ;; the time `ld a,l` ran, L no longer held the true remainder.
    ld bc, #1000
    call gdsn_count
    ld (gc_tb_digits+0), a
    ld bc, #100
    call gdsn_count
    ld (gc_tb_digits+1), a
    ld bc, #10
    call gdsn_count
    ld (gc_tb_digits+2), a
    ld a, l
    ld (gc_tb_digits+3), a            ;; units — always kept, even if 0

    ;; PHASE 2: draw left to right from the first nonzero digit (leading
    ;; zeros suppressed, matching gc_word2asc's convention), always
    ;; through to the units digit. Plain fallthrough cascade — simpler and
    ;; harder to get wrong than a generic loop for a fixed 4 digits.
    ld a, (gc_tb_digits+0)
    or a
    jr nz, gdsn_from_d0
    ld a, (gc_tb_digits+1)
    or a
    jr nz, gdsn_from_d1
    ld a, (gc_tb_digits+2)
    or a
    jr nz, gdsn_from_d2
    jr gdsn_from_d3
gdsn_from_d0:
    ld a, (gc_tb_digits+0)
    call gdsn_draw_digit
gdsn_from_d1:
    ld a, (gc_tb_digits+1)
    call gdsn_draw_digit
gdsn_from_d2:
    ld a, (gc_tb_digits+2)
    call gdsn_draw_digit
gdsn_from_d3:
    ld a, (gc_tb_digits+3)
    call gdsn_draw_digit

    ld a, (gc_tb_x)
    ld c, a
    ret

;; gdsn_count (internal): counts how many times BC divides out of HL via
;; repeated subtraction (same technique as gw_digit above) — pure
;; arithmetic, no drawing. Input: HL = remaining value, BC = divisor.
;; Output: HL = remainder, A = count (the digit). Modified: AF, BC, HL
gdsn_count:
    push bc
    xor a
    ld (gc_tb_count), a
gdsn_count_loop:
    or a
    sbc hl, bc
    jr c, gdsn_count_restore
    ld a, (gc_tb_count)
    inc a
    ld (gc_tb_count), a
    jr gdsn_count_loop
gdsn_count_restore:
    add hl, bc
    pop bc
    ld a, (gc_tb_count)
    ret

;; gdsn_draw_digit (internal): Input: A = digit (0-9). Draws at (gc_tb_x,
;; gc_tb_y) in gc_tb_pen, then advances gc_tb_x by one digit-width.
;; Modified: AF, BC, DE, HL
gdsn_draw_digit:
    push af                           ;; stash the digit across the address calc
    ld a, (gc_tb_y)
    ld b, a
    ld a, (gc_tb_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl                         ;; de = dst
    ld a, (gc_tb_pen)
    ld b, a                           ;; b = colour, only safe to set NOW —
                                       ;; cpct_getScreenPtr_asm needed b=y
    pop af                            ;; a = digit
    call sys_text_draw_small_char_number
    ld a, (gc_tb_x)
    add a, #S_SMALL_NUMBERS_WIDTH
    ld (gc_tb_x), a
    ret

;; gc_tb_draw_glyph (internal, topbar-only — distinct from combat.s's own
;; gc_draw_small_digit_at below, different signature): Input: A = digit
;; (0-9, or 10 for the '/' glyph), B = y, C = x. Draws at (C, B) in
;; TOPBAR_PEN. Output: C = x + S_SMALL_NUMBERS_WIDTH (the caller's next
;; cursor position — NOT left untouched: it must be computed and stashed
;; in memory (gc_tb_next_x) BEFORE calling sys_text_draw_small_char_number,
;; then reloaded into C right before this returns, because THAT function
;; also clobbers BC (its own documented "Modified: AF, BC, DE, HL, IX") —
;; a first attempt at this only preserved C across cpct_getScreenPtr_asm's
;; own clobber and tail-jumped into sys_text_draw_small_char_number, so C
;; came back garbage anyway, just corrupted by a different callee (real
;; bug hit in testing: life-max and the step number both landed wrong).
;; Modified: AF, BC, DE, HL
gc_tb_draw_glyph:
    push af                           ;; stash the digit across the address calc
    ld a, c
    add a, #S_SMALL_NUMBERS_WIDTH
    ld (gc_tb_next_x), a              ;; compute+stash the advance NOW, before
                                       ;; b/c get clobbered by anything below
    ld de, #0xC000
    call cpct_getScreenPtr_asm        ;; still uses the ORIGINAL live b=y,c=x
    ex de, hl                         ;; de = dst
    ld b, #TOPBAR_PEN
    pop af                            ;; a = digit, restored
    call sys_text_draw_small_char_number  ;; also clobbers bc — NOT a tail
                                           ;; call, so we can fix c up after
    ld a, (gc_tb_next_x)
    ld c, a
    ret

;; POTION_SLOT_* — 3 fixed slots in a row just below the topbar,
;; solid-colour 12x16px icons (assets/sprites/potions.png, 8 frames).
POTION_SLOT_Y  = 20    ;; below TOPBAR_Y(8)+S_TOPBAR_ICONS_HEIGHT(8), few px gap
POTION_SLOT_W  = 6     ;; bytes (12px)
POTION_SLOT_GAP = 2    ;; bytes between slots
POTION_SLOT_X0 = 2
POTION_SLOT_X1 = POTION_SLOT_X0+POTION_SLOT_W+POTION_SLOT_GAP
POTION_SLOT_X2 = POTION_SLOT_X1+POTION_SLOT_W+POTION_SLOT_GAP
S_POTIONS_WIDTH  = 6    ;; bytes (12px, mode 0)
S_POTIONS_HEIGHT = 16   ;; px

;;-----------------------------------------------------------------
;; game_draw_potion_slots
;;   Draws the 3 fixed potion-inventory slots from run_potions — a real
;;   icon for a filled slot, an erased (blank) box for POTION_EMPTY.
;;   Modified: AF, BC, DE, HL
game_draw_potion_slots::
    ld a, (run_potions+0)
    ld b, #POTION_SLOT_X0
    call gdps_one_slot
    ld a, (run_potions+1)
    ld b, #POTION_SLOT_X1
    call gdps_one_slot
    ld a, (run_potions+2)
    ld b, #POTION_SLOT_X2
    jp gdps_one_slot

;;-----------------------------------------------------------------
;; gdps_one_slot (internal)
;;   Input: A = potion id (or POTION_EMPTY), B = slot's x
;;   Modified: AF, BC, DE, HL
gdps_one_slot:
    cp #POTION_EMPTY
    jr nz, gdps_draw
    ld c, b
    ld b, #POTION_SLOT_Y
    ld d, #S_POTIONS_HEIGHT
    ld e, #S_POTIONS_WIDTH
    jp gc_erase_row
gdps_draw:
    push af
    ld a, b
    ld (gdps_slot_x), a
    pop af
    ld h, a
    ld e, #(S_POTIONS_WIDTH*S_POTIONS_HEIGHT)
    call sys_util_h_times_e      ;; hl = potion_id * frame_bytes
    ld de, #_s_potions_0
    add hl, de                   ;; hl = sprite pointer for this frame
    ld (gdps_sprite_ptr), hl

    ld a, (gdps_slot_x)
    ld c, a
    ld b, #POTION_SLOT_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl                    ;; de = screen dest

    ld hl, (gdps_sprite_ptr)
    ld c, #S_POTIONS_WIDTH
    ld b, #S_POTIONS_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; game_draw_generic_background
;;   Draws the shared node-screen background (assets/maps/generic.tmx) over
;;   the whole mode-0 screen — every non-combat screen (map, market, rest,
;;   event, chest, reward) calls this instead of sys_render_clear_front_
;;   buffer at each of its own full-redraw points. Same 20x25 dimensions
;;   and same tileset as combat's own background (assets/maps/combat-
;;   tileset.png) — reconfigures easytilemaps for that 20x25 view every
;;   call (gc_set_tilemap_20x25, game/combat.s; cheap, and required since
;;   another screen may have left a different view configured — e.g.
;;   reward.s's band.tmx strip is 20x1, see gc_set_tilemap_band). Only the
;;   tilemap pointer passed to the draw call differs from
;;   game_combat_draw_background's.
;;   Input:
;;   Output:
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
game_draw_generic_background::
    call gc_set_tilemap_20x25
    ld hl, #0xC000                     ;; screen start, char line 0, 4-byte
                                       ;; aligned -- satisfies drawTilemap's
                                       ;; alignment requirement trivially
    ld de, #_g_generic_tilemap
    jp cpct_etm_drawTilemap4x8_ag_asm

;;-----------------------------------------------------------------
;; game_draw_band_background
;;   Draws the decorative band (assets/maps/band.tmx -- one 8px-tall row,
;;   same shared tileset as the other backgrounds) at BAND_X,BAND_Y
;;   (game/combat.h.s). Call after game_draw_generic_background, which
;;   leaves the 20x25 view configured -- gc_set_tilemap_band (game/
;;   combat.s) reconfigures easytilemaps for this 20x1 view first.
;;   Input:
;;   Output:
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
game_draw_band_background::
    call gc_set_tilemap_band
    cpctm_screenPtr_asm hl, 0xC000, BAND_X, BAND_Y   ;; drawTilemap4x8_ag_asm
                                     ;; wants its dest in HL, NOT DE (unlike
                                     ;; cpct_drawSprite_asm/sys_text_draw_
                                     ;; string's DE convention)
    ld de, #_g_band_tilemap
    jp cpct_etm_drawTilemap4x8_ag_asm

;;-----------------------------------------------------------------
;; _card_buf -- resident 336-byte staging buffer for one card frame,
;; copied out of extra RAM bank 0 by gc_draw_card before each blit.
;; Own area so build_config.mk can pin it with -Wl-b_CARD_BUF.
;;-----------------------------------------------------------------
.area _CARD_BUF
_card_buf:: .ds S_CARDS_FRAME_BYTES
