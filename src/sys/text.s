;;-----------------------------LICENSE NOTICE------------------------------------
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

;; Ported from model01/src/sys/text.s (itself shared lineage with DeckHero's
;; sys/text.s — same font asset, same FONT_WIDTH/HEIGHT, same char-index
;; mapping). Trimmed to what's needed now: init, string utilities, char/string
;; drawing. NOT ported: sys_text_num2str8 / draw_small_char_number /
;; draw_small_number — those need a small-numbers icon asset and
;; sys_render_drawSpriteMaskedAlignedColorizeM0_asm, neither of which exist in
;; DeckTower yet. Add them back the same way (copy from model01) once a screen
;; actually needs to print numbers.
;;
;; sys_text_draw_char recolors glyphs via a palette swap-color trick, which
;; assumes the same fixed palette layout as model01's own g_palette0 (bright
;; white in position 16, yellow in 7, orange in 6, blue in 2, bright red in 5,
;; mauve in 12 — see the comment above _swapColors below). DeckTower currently
;; reuses DeckHero's PALETTE0, a different ordering — text will render in
;; whatever color happens to fall where the trick expects white, until this is
;; verified/aligned in an emulator.

.module text_manager

.include "cpctelera.h.s"
.include "globals.inc"

FONT_WIDTH = 2
FONT_HEIGHT = 9

;;
;; Start of _DATA area
;;
.area _DATA

aux_txt:: .ds 20
sys_text_font: .dw 0

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; sys_text_init
;;
;;  Registers the game-provided font sprite base.
;;  Input: HL = font sprite base
;;  Output:
;;  Modified: None
;;
sys_text_init::
    ld (sys_text_font), hl
    ret

;;-----------------------------------------------------------------
;;
;; sys_text_str_length
;;
;;  Counts characters up to the terminating zero byte.
;;  Input: HL = zero-terminated string
;;  Output: A = character count
;;  Modified: AF, B, HL
;;
sys_text_str_length::
    ld b, #0
str_length_loop:
    ld a, (hl)
    or a
    jr z, str_length_exit
    inc b
    inc hl
    jr str_length_loop
str_length_exit:
    ld a, b
    ret

;;-----------------------------------------------------------------
;;
;; sys_text_str_copy
;;
;;  Copies the nonzero characters of a string to a destination buffer.
;;  Input: HL = source string; DE = destination buffer
;;  Output: DE points one byte past copied data; no terminator is appended
;;  Modified: AF, BC, DE, HL
;;
sys_text_str_copy::
    ld (str_copy_savehl), hl
    call sys_text_str_length
str_copy_savehl = .+1
    ld hl, #0000
    ld b, #0
    ld c, a
    ldir
    ret

;;-----------------------------------------------------------------
;;
;; sys_text_str_cmp
;;
;;  Compares two zero-terminated strings.
;;  Input: HL = first string; DE = second string
;;  Output: A = 1 when equal, A = 0 otherwise
;;  Modified: AF, BC, DE, HL
;;
sys_text_str_cmp::
    ld a, (hl)
    or a
    jr z, str_cmp_check_last_pair
    push af
    ld a, (de)
    or a
    jr z, str_cmp_exit_false
    pop bc
    cp b
    jr nz, str_cmp_exit_false
    inc hl
    inc de
    jr sys_text_str_cmp
str_cmp_check_last_pair:
    ld a, (de)
    or a
    jr nz, str_cmp_exit_false
str_cmp_exit_true:
    ld a, #1
    ret
str_cmp_exit_false:
    xor a
    ret

;;-----------------------------------------------------------------
;;
;; sys_text_draw_char
;;
;;  Recolors and draws one font glyph with masked transparency.
;;  Input: HL = glyph sprite; DE = video address; A = color (0-5); C = width; B = height
;;  Output:
;;  Modified: AF, BC, DE, HL, IX
;;
sys_text_draw_char::
    push de
    push bc
    push hl
    ld l, a
    sla a
    sla a       ;; multiply color by 5 to get correct color index
    add a, l
    ld hl, #_swapColors
    add_hl_a
    push hl
    pop ix
    ld h, c
    ld e, b
    call sys_util_h_times_e
    ld b, h
    ld c, l
    pop hl
    ld de, #_char_buffer
_std_loop:
    ld a, (hl)
    cp #0x55
    jr z, _std_first_byte
    cp #0xee
    jr z, _std_second_byte
    cp #0xdd
    jr z, _std_third_byte
    cp #0xff
    jr z, _std_forth_byte
    cp #0xaa
    jr z, _std_fifth_byte
    jr _std_continue
_std_first_byte:
    ld a, 0(ix)
    jr _std_modified_byte
_std_second_byte:
    ld a, 1(ix)
    jr _std_modified_byte
_std_third_byte:
    ld a, 2(ix)
    jr _std_modified_byte
_std_forth_byte:
    ld a, 3(ix)
    jr _std_modified_byte
_std_fifth_byte:
    ld a, 4(ix)
_std_modified_byte:
_std_continue:
    ld (de), a
    inc hl
    inc de
    dec c
    ld a, c
    or a
    jr nz, _std_loop
    ld bc, #_char_buffer
    pop ix
    pop de
    ld hl, #transparency_table
    call cpct_drawSpriteMaskedAlignedTable_asm
    ret

;; Important: for the color replacement to work, the shadow color (dark red)
;; must be in the 5th position of the palette. Bright White should be in
;; position 16, Bright Yellow in 7, Orange in 6, Blue in 2, Bright Red in 5,
;; Mauve in 12 (see file header — not yet verified against DeckTower's palette).
_swapColors:
    .db 0x55, 0xee, 0xdd, 0xff, 0xaa   ;; Bright White position 16 in the palette
    .db 0x14, 0x6c, 0x9c, 0x3c, 0x28   ;; Bright Yellow position 7 in the palette
    .db 0x50, 0xe4, 0xd8, 0xF0, 0xA0   ;; Orange position 6 in the palette
    .db 0x04, 0x4c, 0x8c, 0x0c, 0x08   ;; Blue position 2 in the palette
    .db 0x10, 0x64, 0x98, 0x30, 0x20   ;; Bright Red position 5 in the palette
    .db 0x45, 0xce, 0xcd, 0xcf, 0x8a   ;; Mauve position 12 in the palette
_char_buffer:: .db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

;;-----------------------------------------------------------------
;;
;; sys_text_draw_string
;;
;;  Draws a zero-terminated string with the configured font.
;;  Input: HL = string; DE = video address; C = color
;;  Output:
;;  Modified: AF, BC, DE, HL, IX, IY
;;
sys_text_draw_string::
    cpctm_push ix, iy
    ld a, c
    ld (_string_color), a
draw_string_2:
    cpctm_push de, hl
    ld a, (hl)
    or a
    jr z, _draw_string_exit
    cp #32                          ;; space -> next char
    jr z, _next_char
    cp #33                          ;; exclamation sign
    jr z, _exclamation
    cp #58                          ;; colon — the ?@A-Z/digit index formulas
    jr z, _colon                    ;; below collide at ':', so it gets its
                                     ;; own dedicated glyph appended at the
                                     ;; end of the strip (index 47) instead
    cp #58                          ;; digits
    jr c, _numbers
_rest_of_chars:
    sub #44                         ;; chars from ? to Z
    jr _draw_char
_colon:
    ld a, #47
    jr _draw_char
_exclamation:
    ld a, #0
    jr _draw_char
_numbers:
    sub #39
_draw_char:
    push de
    ld h, #FONT_WIDTH
    ld e, #FONT_HEIGHT
    call sys_util_h_times_e         ;; hl = WIDTH * HEIGHT
    ld e, a                         ;; char position
    ld h, l
    call sys_util_h_times_e         ;; hl = WIDTH * HEIGHT * char position
    ld de, (sys_text_font)
    add hl, de
    pop de
    ld c, #FONT_WIDTH
    ld b, #FONT_HEIGHT
    ld a, (_string_color)
    call sys_text_draw_char
_next_char:
    pop hl
    inc hl
    pop de
    inc de
    inc de
    jr draw_string_2
_draw_string_exit:
    cpctm_pop hl, de, iy, ix
    ret
_string_color: .db 0

;;-----------------------------------------------------------------
;;
;; sys_text_draw_small_char_number
;;
;;  Draws one digit (0-9) of DeckHero's small-digit HUD font
;;  (_s_small_numbers_00.._09, assets/small_numbers.png), recoloured on the
;;  fly via cpct_pens2pixelPatternPairM0_asm — OldPen is hardcoded to 15
;;  because that's the pen slot the asset's white ink lands on when
;;  converted under THIS project's own PALETTE0 (position 15 = firmware
;;  colour 26 = white — verified, not assumed; same convention DeckHero's
;;  copy of the asset happens to use too). Ported from DeckHero's
;;  src/sys/text.s. Requires sys_render_drawSpriteMaskedAlignedColorizeM0_asm
;;  (sys/render.s) and this project's transparency_table (main.s).
;;  Input:  A = digit (0-9), DE = video address, B = colour (pen 0-15)
;;  Output:
;;  Modified: AF, BC, DE, HL, IX
;;
sys_text_draw_small_char_number::
    push de

    ld h, #10
    ld e, a
    call sys_util_h_times_e         ;; l = 10 * digit

    ld a, b
    ld (stdscn_color), a

    ld b, #0
    ld c, l
    ld hl, #_s_small_numbers_00
    add hl, bc
    push hl

    ld d, #15                       ;; OldPen: white, see doc comment above
stdscn_color = . + 1
    ld e, #0                        ;; NewPen: self-modified from the B param
    call cpct_pens2pixelPatternPairM0_asm
    ex de, hl

    pop af
    pop de
    ld c, #S_SMALL_NUMBERS_WIDTH
    ld b, #S_SMALL_NUMBERS_HEIGHT
    push ix
    push iy                         ;; sys_render_drawSpriteMaskedAlignedColorizeM0_asm
                                     ;; uses IY as scratch and does NOT restore it (only
                                     ;; IX) — real bug hit in testing: when this runs
                                     ;; while sys_input_generic_update (sys/input.s) is
                                     ;; mid-dispatch, IY is that routine's own live
                                     ;; key-table walk pointer; clobbering it here made
                                     ;; the dispatcher resume scanning from garbage
                                     ;; memory and jump to a random "handler" address,
                                     ;; resetting the emulator. Save/restore it here too.
    ld ix, #transparency_table
    call sys_render_drawSpriteMaskedAlignedColorizeM0_asm
    pop iy
    pop ix
    ret
