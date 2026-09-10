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

;;
;; Start of _DATA area
;;
.area _DATA

gc_erow_y:      .db 0
gc_erow_x:       .db 0
gc_erow_h:        .db 0
gc_erow_w:         .db 0
gc_erow_chunk:      .db 0
gc_draw_card_flags: .db 0   ;; gc_draw_card's own id+flag byte, stashed across
                             ;; the base-sprite draw so the overlay check
                             ;; below survives cpct_drawSprite_asm clobbering A
gc_draw_card_dst:    .dw 0  ;; ditto for the destination address (DE gets
                             ;; clobbered by cpct_drawSprite_asm too)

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
    and #CARD_ID_MASK
    ld hl, #_s_cards_00
    ld bc, #(S_CARDS_WIDTH*S_CARDS_HEIGHT)
gdcard_loop:
    or a
    jr z, gdcard_frame_found
    add hl, bc
    dec a
    jr gdcard_loop
gdcard_frame_found:
    ld c, #S_CARDS_WIDTH
    ld b, #S_CARDS_HEIGHT
    call cpct_drawSprite_asm

    ld a, (gc_draw_card_flags)
    and #CARD_UPGRADED_BIT
    ret z                              ;; not upgraded: base sprite is all there is

    ld hl, #(_s_cards_00 + (S_CARDS_WIDTH*S_CARDS_HEIGHT*CARD_OVERLAY_FRAME))
    push hl
    pop bc                             ;; bc = overlay sprite ptr (masked draw wants source in BC)
    ld de, (gc_draw_card_dst)
    ld__ixl #S_CARDS_WIDTH
    ld__ixh #S_CARDS_HEIGHT
    ld hl, #transparency_table
    jp cpct_drawSpriteMaskedAlignedTable_asm
