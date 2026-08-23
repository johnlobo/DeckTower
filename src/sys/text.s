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
;; sys_text_draw_char recolors glyphs via a palette swap-color trick — 11
;; colours available (dark red/pen3 dropped, looked wrong on screen — see
;; git history for its byte values if ever worth revisiting), VERIFIED
;; correct against DeckTower's actual PALETTE0
;; (2026-08-20, on-screen colour test). See the comment above _swapColors
;; below for the exact mechanism and how to add more colours.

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

;; VERIFIED against DeckTower's actual PALETTE0 (2026-08-20, on-screen colour
;; test in game/app.s's boot prompt, all 6 original entries confirmed
;; correct). Reverse-engineered exact mechanism: the font glyphs are
;; antialiased — each byte encodes 2 sub-pixels (X=pixelA, Y=pixelB) via
;; Mode 0's bit-interleave (X = bit7,bit3,bit5,bit1 as a 4-bit value; Y =
;; bit6,bit2,bit4,bit0), and the 5 marker bytes decode to (X,Y) pairs of
;; (0,15) (15,3) (3,15) (15,15) (15,0) — i.e. some sub-pixels are the "ink"
;; (pen 15/white) and get recoloured, others (0, 3) are a FIXED antialiasing
;; accent that never changes regardless of target colour. Each row below
;; simply replaces every 15-component with that row's target pen and
;; re-encodes — see the git history for the derivation script if new rows
;; are ever needed again. Row order = colour index (0-10) passed to
;; sys_text_draw_string's C parameter; target pen numbers are DeckTower's
;; own PALETTE0 slots (0-indexed), not firmware colour codes -- so a row's
;; VISIBLE colour tracks whatever firmware colour PALETTE0 currently
;; assigns to that pen slot, and goes stale the moment PALETTE0 changes
;; (as it did 2026-08-21, matching a reference image's JASC-PAL swatch —
;; see g_palette0.c). Names below are re-verified for the CURRENT palette;
;; if PALETTE0 changes again, re-check every row's name here too, don't
;; assume the encoding still means what the label says.
_swapColors:
    .db 0x55, 0xee, 0xdd, 0xff, 0xaa   ;; 0: White          (pen15, firmware26 Bright White)
    .db 0x14, 0x6c, 0x9c, 0x3c, 0x28   ;; 1: Magenta        (pen6,  firmware4  Magenta -- real
                                       ;;    purple/morado, used for card names)
    .db 0x50, 0xe4, 0xd8, 0xF0, 0xA0   ;; 2: Orange         (pen5,  firmware15 Orange)
    .db 0x04, 0x4c, 0x8c, 0x0c, 0x08   ;; 3: Bright Blue    (pen2,  firmware2  Bright Blue)
    .db 0x10, 0x64, 0x98, 0x30, 0x20   ;; 4: Bright Red     (pen4,  firmware6  Bright Red)
    .db 0x45, 0xce, 0xcd, 0xcf, 0x8a   ;; 5: Bright Green   (pen11, firmware18 Bright Green)
    .db 0x41, 0xc6, 0xc9, 0xc3, 0x82   ;; 6: Yellow         (pen9,  firmware12 Yellow -- used
                                       ;;    for upgraded-card names)
    .db 0x05, 0x4e, 0x8d, 0x0f, 0x0a   ;; 7: Green          (pen10, firmware9  Green)
    .db 0x01, 0x46, 0x89, 0x03, 0x02   ;; 8: Bright Yellow  (pen8,  firmware24 Bright Yellow)
    .db 0x11, 0x66, 0x99, 0x33, 0x22   ;; 9: Bright Cyan    (pen12, firmware20 Bright Cyan)
    .db 0x51, 0xe6, 0xd9, 0xf3, 0xa2   ;; 10: Sky Blue      (pen13, firmware11 Sky Blue)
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

;;-----------------------------------------------------------------
;;
;; sys_text_draw_big_char_number
;;
;;  Same recolour trick as sys_text_draw_small_char_number, but draws one
;;  digit (0-9) at the REGULAR font's size (FONT_WIDTH x FONT_HEIGHT, same
;;  glyph frames sys_text_draw_string itself uses) instead of the small HUD
;;  digit font. Exists so a number embedded in regular text (e.g. a card
;;  description's damage value) can be recoloured in place without looking
;;  mismatched in size against the surrounding white text — sys_text_draw_
;;  char's own colouring (the _swapColors byte-substitution table above)
;;  is NOT used here: it's flagged unverified for this project's actual
;;  PALETTE0 ordering (see its header comment), whereas this routine reuses
;;  the SAME proven cpct_pens2pixelPatternPairM0_asm + colorize-blit
;;  pipeline already confirmed correct for this palette (small numbers,
;;  status icons, intention). Frame index = digit + 9, same "sub 39 from
;;  ASCII '0'" mapping draw_string_2 itself uses for digits.
;;  Input:  A = digit (0-9), DE = video address, B = colour (pen 0-15)
;;  Output:
;;  Modified: AF, BC, DE, HL, IX
;;
sys_text_draw_big_char_number::
    push de

    add a, #9                       ;; digit -> font strip frame index
    ld h, #(FONT_WIDTH*FONT_HEIGHT) ;; bytes per frame
    ld e, a
    call sys_util_h_times_e         ;; hl = frame_index * bytes_per_frame —
                                     ;; unlike small_numbers (max offset 90,
                                     ;; always < 256), the big font's max
                                     ;; offset is 18*18=324, so the high
                                     ;; byte (H) is real here and must not
                                     ;; be dropped (sys_util_h_times_e
                                     ;; itself already sets D=0, so DE holds
                                     ;; the full 16-bit product too)
    ld a, b
    ld (stdbcn_color), a

    ld b, h
    ld c, l
    ld hl, #_s_font_0
    add hl, bc
    push hl

    ld d, #15                       ;; OldPen: white, same verified slot as
stdbcn_color = . + 1                ;; sys_text_draw_small_char_number
    ld e, #0                        ;; NewPen: self-modified from the B param
    call cpct_pens2pixelPatternPairM0_asm
    ex de, hl

    pop af
    pop de
    ld c, #FONT_WIDTH
    ld b, #FONT_HEIGHT
    push ix
    push iy                         ;; see sys_text_draw_small_char_number's
                                     ;; comment — same IY-clobber gotcha
    ld ix, #transparency_table
    call sys_render_drawSpriteMaskedAlignedColorizeM0_asm
    pop iy
    pop ix
    ret
