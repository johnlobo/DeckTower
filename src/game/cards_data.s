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

.module game_cards_data

.include "cpctelera.h.s"
.include "game/cards_data.h.s"
.include "globals.inc"

;;
;; Start of _DATA area
;;

.area _DATA

;; ALL CAPS, no '+' or '%' (sys_text_draw_string's font strip covers space,
;; !,-./ digits, ':' and A-Z only — see sys/text.s). "PRECISE SLASH"'s bonus
;; vs Vulnerable is worded as a flat extra-damage instance ("4 VS VUL") since
;; the engine has no percentage-modifier opcode, only OP_DAMAGE_IF_STATUS's
;; flat bonus — see design/cards.md's note on the 40->25 trim for why no
;; card here needs anything beyond that.
gc_card_desc::
    .dw gc_desc_0,  gc_desc_1,  gc_desc_2,  gc_desc_3,  gc_desc_4
    .dw gc_desc_5,  gc_desc_6,  gc_desc_7,  gc_desc_8,  gc_desc_9
    .dw gc_desc_10, gc_desc_11, gc_desc_12, gc_desc_13, gc_desc_14
    .dw gc_desc_15, gc_desc_16, gc_desc_17, gc_desc_18, gc_desc_19
    .dw gc_desc_20, gc_desc_21, gc_desc_22, gc_desc_23, gc_desc_24
    .dw gc_desc_25, gc_desc_26, gc_desc_27

;; Starter deck (ids 0-2, game/run.s's game_run_init_new)
gc_desc_0:  .asciz "SLASH: 6DMG"
gc_desc_1:  .asciz "GUARD: 5BLK"
gc_desc_2:  .asciz "CHARGE: 8DMG, 2VUL"

;; Common (ids 3-16, 14 cards)
gc_desc_3:  .asciz "SWIFT CUT: 3DMG, EXH"
gc_desc_4:  .asciz "TWIN STRIKE: 4DMG X2"
gc_desc_5:  .asciz "THRUST: 10DMG"
gc_desc_6:  .asciz "SCYTHE: 5DMG TO ALL"
gc_desc_7:  .asciz "BASTION: 8BLK"
gc_desc_8:  .asciz "BRACE: 3BLK, DRAW 1"
gc_desc_9:  .asciz "WAR CRY: 2STR"
gc_desc_10: .asciz "FOCUS: 2DEX"
gc_desc_11: .asciz "VENOMOUS TOUCH: 2DMG, 3PSN"
gc_desc_12: .asciz "TAUNT: 2WEAK"
gc_desc_13: .asciz "EXPOSE: 2VUL"
gc_desc_14: .asciz "ARMOR UP: 12BLK"
gc_desc_15: .asciz "PRECISE SLASH: 9DMG, 4 VS VUL"
gc_desc_16: .asciz "FLURRY: 4DMG X3"

;; Uncommon (ids 17-24, 8 cards)
gc_desc_17: .asciz "GREATSWORD: 16DMG"
gc_desc_18: .asciz "VENOMOUS MIST: 6PSN ALL"
gc_desc_19: .asciz "JUDGMENT: 20DMG, EXH"
gc_desc_20: .asciz "MASS WEAKEN: 3WEAK ALL"
gc_desc_21: .asciz "BITE: 8DMG, HEAL"
gc_desc_22: .asciz "ABSOLUTE BLOCK: 15BLK, EXH"
gc_desc_23: .asciz "SWIFT THEFT: DRAW 2, EXH"
gc_desc_24: .asciz "OFFERING: LOSE 3, DRAW 3"

;; Rare (ids 25-27, 3 cards)
gc_desc_25: .asciz "COLOSSAL FIST: 30DMG"
gc_desc_26: .asciz "EPIDEMIC: 10PSN, EXH"
gc_desc_27: .asciz "POWER WAVE: 15DMG ALL, EXH"

;; Character offset (0-based) of the first digit of the primary DMG/BLK
;; number in each description above — used by combat.s's gc_draw_desc_
;; effective to overwrite that number in place when Fuerza/Debilidad/
;; Destreza/Vulnerable change it. Only meaningful for cards whose FIRST
;; bytecode opcode is OP_DAMAGE/OP_DAMAGE_REPEAT/OP_BLOCK (gc_draw_desc_
;; effective returns before reaching any other card) — 0 is filler for
;; everything else (status/draw/energy/lose-life/heal/damage-all cards).
gc_card_desc_num_offset::
    .db 7, 7, 8            ;; 0-2: starter
    .db 11, 13, 8, 0, 9    ;; 3-7
    .db 7, 0, 0, 16, 0     ;; 8-12
    .db 0, 10, 15, 8       ;; 13-16
    .db 12, 0, 10, 0       ;; 17-20
    .db 6, 16, 0, 0        ;; 21-24
    .db 15, 0, 0           ;; 25-27

;; NOTE: assets/cards.png was originally 43 frames in the pre-trim id order,
;; which needed a gc_card_sprite_frame translation table here (id -> real
;; frame index) since the 40->25 trim compacted/reordered ids without the
;; art being re-exported. User has since re-authored cards.png down to 28
;; frames in THIS module's own id order (0-2 starter, 3-16 common, 17-24
;; uncommon, 25-27 rare) — frame index == card id directly now, table
;; removed. If cards.png's frame order and this file's id order ever
;; diverge again, that table is the fix (see git history for its old shape).

gc_card_cost:: .db 1, 1, 2                             ;; 0-2 starter
               .db 0, 1, 2, 1, 1, 0, 1, 1, 1, 1, 1, 2, 2, 2    ;; 3-16 common
               .db 2, 2, 3, 2, 2, 2, 0, 1                       ;; 17-24 uncommon
               .db 3, 2, 3                                      ;; 25-27 rare

gc_card_bytecode::
    .dw gc_bc_0,  gc_bc_1,  gc_bc_2,  gc_bc_3,  gc_bc_4
    .dw gc_bc_5,  gc_bc_6,  gc_bc_7,  gc_bc_8,  gc_bc_9
    .dw gc_bc_10, gc_bc_11, gc_bc_12, gc_bc_13, gc_bc_14
    .dw gc_bc_15, gc_bc_16, gc_bc_17, gc_bc_18, gc_bc_19
    .dw gc_bc_20, gc_bc_21, gc_bc_22, gc_bc_23, gc_bc_24
    .dw gc_bc_25, gc_bc_26, gc_bc_27

gc_bc_0:  .db OP_DAMAGE, 6, OP_END                                          ;; Slash
gc_bc_1:  .db OP_BLOCK, 5, OP_END                                           ;; Guard
gc_bc_2:  .db OP_DAMAGE, 8, OP_APPLY_STATUS, STATUS_VULN, 2, OP_END         ;; Charge

gc_bc_3:  .db OP_DAMAGE, 3, OP_EXHAUST, OP_END                              ;; Swift Cut
gc_bc_4:  .db OP_DAMAGE_REPEAT, 4, 2, OP_END                                ;; Twin Strike
gc_bc_5:  .db OP_DAMAGE, 10, OP_END                                         ;; Thrust
gc_bc_6:  .db OP_DAMAGE_ALL, 5, OP_END                                      ;; Scythe
gc_bc_7:  .db OP_BLOCK, 8, OP_END                                           ;; Bastion
gc_bc_8:  .db OP_BLOCK, 3, OP_DRAW, 1, OP_END                               ;; Brace
gc_bc_9:  .db OP_APPLY_STATUS_SELF, STATUS_STR, 2, OP_END                   ;; War Cry
gc_bc_10: .db OP_APPLY_STATUS_SELF, STATUS_DEX, 2, OP_END                   ;; Focus
gc_bc_11: .db OP_DAMAGE, 2, OP_APPLY_STATUS, STATUS_POISON, 3, OP_END       ;; Venomous Touch
gc_bc_12: .db OP_APPLY_STATUS, STATUS_WEAK, 2, OP_END                       ;; Taunt
gc_bc_13: .db OP_APPLY_STATUS, STATUS_VULN, 2, OP_END                       ;; Expose
gc_bc_14: .db OP_BLOCK, 12, OP_END                                          ;; Armor Up
gc_bc_15: .db OP_DAMAGE, 9, OP_DAMAGE_IF_STATUS, 4, STATUS_VULN, OP_END     ;; Precise Slash
gc_bc_16: .db OP_DAMAGE_REPEAT, 4, 3, OP_END                                ;; Flurry

gc_bc_17: .db OP_DAMAGE, 16, OP_END                                         ;; Greatsword
gc_bc_18: .db OP_APPLY_STATUS_ALL, STATUS_POISON, 6, OP_END                 ;; Venomous Mist
gc_bc_19: .db OP_DAMAGE, 20, OP_EXHAUST, OP_END                             ;; Judgment
gc_bc_20: .db OP_APPLY_STATUS_ALL, STATUS_WEAK, 3, OP_END                   ;; Mass Weaken
gc_bc_21: .db OP_DAMAGE, 8, OP_HEAL_SELF_BY_DAMAGE, OP_END                  ;; Bite
gc_bc_22: .db OP_BLOCK, 15, OP_EXHAUST, OP_END                              ;; Absolute Block
gc_bc_23: .db OP_DRAW, 2, OP_EXHAUST, OP_END                                ;; Swift Theft
gc_bc_24: .db OP_LOSE_LIFE, 3, OP_DRAW, 3, OP_END                           ;; Offering

gc_bc_25: .db OP_DAMAGE, 30, OP_END                                         ;; Colossal Fist
gc_bc_26: .db OP_APPLY_STATUS, STATUS_POISON, 10, OP_EXHAUST, OP_END        ;; Epidemic
gc_bc_27: .db OP_DAMAGE_ALL, 15, OP_EXHAUST, OP_END                         ;; Power Wave

;; Scratch used by gc_draw_card_desc (below) — also read by game/combat.s's
;; gc_draw_desc_effective (gc_desc_rest_ptr/gc_desc_name_len, to place the
;; effective-value overlay right after the drawn text) and by callers that
;; need to know whether the card just drawn was upgraded (gc_desc_upgraded).
gc_desc_ptr:      .dw 0
gc_desc_name_buf: .ds 20
gc_desc_rest_ptr: .dw 0
gc_desc_name_len: .db 0
gc_desc_upgraded: .db 0            ;; non-zero if the last-drawn card carries CARD_UPGRADED_BIT
gcd_x: .db 0
gcd_y: .db 0

.area _CODE

;;-----------------------------------------------------------------
;;
;; gc_draw_card_desc
;;
;;  Draws one card's description ("NAME: effect") at a given screen
;;  position, split at the colon: the name (+colon) in Sky Blue for a
;;  normal card or Bright Yellow for an upgraded one, the effect text
;;  after it in white. Shared by game/combat.s (hand selection) and
;;  game/reward.s (post-combat reward screen) — also meant for the
;;  future market screen — so the split-and-colour logic and its colour
;;  choice only exist in one place.
;;
;;  Does NOT erase the row first (callers' erase geometry differs per
;;  screen) and does NOT draw any cost badge (see sys_text_draw_small_
;;  char_number call sites, separate per screen since hand cards show a
;;  badge on the card art itself while reward/market may not).
;;
;;  Input:  B = y (px), C = x (bytes), A = card id (raw, bit 7 = CARD_
;;          UPGRADED_BIT)
;;  Output: gc_desc_rest_ptr/gc_desc_name_len/gc_desc_upgraded set, for a
;;          caller that wants to overlay something after the text (e.g.
;;          combat.s's gc_draw_desc_effective)
;;  Modified: AF, BC, DE, HL
;;
gc_draw_card_desc::
    push af                         ;; save card id (ld (nn),r only works for r=a)
    ld a, b
    ld (gcd_y), a
    ld a, c
    ld (gcd_x), a
    pop af
    push af
    and #CARD_UPGRADED_BIT
    ld (gc_desc_upgraded), a
    pop af
    and #CARD_ID_MASK                ;; strip CARD_UPGRADED_BIT before indexing
    add a, a                        ;; *2, word table
    ld hl, #gc_card_desc
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gc_desc_ptr), a
    inc hl
    ld a, (hl)
    ld (gc_desc_ptr+1), a

    ;; Split the description at the colon: copies "NAME:" out of the
    ;; shared gc_card_desc string into scratch, NUL-terminated right after
    ;; the colon — never touches the read-only description table itself.
    ld hl, (gc_desc_ptr)
    ld de, #gc_desc_name_buf
    ld b, #0                        ;; b = name length incl. colon (chars)
gcd_copy_name:
    ld a, (hl)
    ld (de), a
    inc hl
    inc de
    inc b
    or a
    jr z, gcd_name_copied            ;; hit the string's own NUL (shouldn't
                                     ;; happen — every description has a
                                     ;; colon — but don't run off the end)
    cp #58                          ;; ':'
    jr nz, gcd_copy_name
    xor a
    ld (de), a                      ;; NUL-terminate right after the colon
gcd_name_copied:
    ld (gc_desc_rest_ptr), hl       ;; hl now points right after the colon
    ld a, b
    ld (gc_desc_name_len), a

    ld a, (gcd_y)
    ld b, a
    ld a, (gcd_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_desc_name_buf
    ld a, (gc_desc_upgraded)
    ld c, #10                       ;; colour index 10 = Sky Blue (sys/text.s)
    or a
    jr z, gcd_color_set
    ld c, #8                        ;; upgraded cards: Bright Yellow (index 8)
gcd_color_set:
    call sys_text_draw_string

    ld a, (gc_desc_name_len)
    add a, a                        ;; *FONT_WIDTH (2 bytes/char)
    ld b, a
    ld a, (gcd_x)
    add a, b                        ;; + the row's own x start
    ld c, a
    ld a, (gcd_y)
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (gc_desc_rest_ptr)
    ld c, #0                        ;; bright white
    jp sys_text_draw_string
