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

.module game_combat

.include "cpctelera.h.s"
.include "game/combat.h.s"
.include "game/map.h.s"          ;; NODE_ELITE/NODE_BOSS, for combat_encounter_type
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

pc_state::            .ds sizeof_pc
ec_state::             .ds sizeof_ec * COMBAT_MAX_ENEMIES
combat_enemy_count::   .db 0

combat_hand::         .ds COMBAT_HAND_MAX
combat_hand_count::    .db 0
combat_hand_sel::       .db 0

combat_deck::            .ds COMBAT_DECK_MAX
combat_deck_count::       .db 0
combat_discard::            .ds COMBAT_DECK_MAX
combat_discard_count::       .db 0
combat_exhaust::               .ds COMBAT_DECK_MAX
combat_exhaust_count::          .db 0
gc_shuffle_i: .db 0
gc_shuffle_j:  .db 0
gc_shuffle_tmp: .db 0

;; Scratch for hand rendering (never reentered mid-draw).
gc_card_id: .db 0
gc_card_x:   .db 0
gc_hand_i:   .db 0
gc_hand_y:    .db 0
gc_desc_ptr:   .dw 0
gc_cost_digit:  .db 0
gc_hand_input_locked: .db 0

;; TEMP status-line text per card id (matches the test hand in game_combat_init
;; and design/cards.md's sprite-strip order). Real text comes from the card
;; catalog once game/cards_data.s exists — see combat.h.s.
gc_card_desc:
    .dw gc_desc_0, gc_desc_1, gc_desc_2, gc_desc_3, gc_desc_4
    .dw gc_desc_5, gc_desc_6, gc_desc_7, gc_desc_8, gc_desc_9
;; ALL CAPS, no '+': sys_text_draw_string's font strip covers space, !,-./
;; digits, ':' (dedicated glyph at index 47, appended to font_chars_0.png —
;; see sys/text.s's draw_string_2 _colon case; ':' used to alias onto digit
;; '5' before this, a real bug hit in testing) and A-Z. Lowercase
;; and '+' render as garbage glyphs (hit as a real bug, screenshot showed it).
gc_desc_0: .asciz "HIT: 6DMG"
gc_desc_1: .asciz "GUARD: 5BLK"
gc_desc_2: .asciz "CHARGE: 8DMG, 2VUL"
gc_desc_3: .asciz "SWIFT CUT: 3DMG, EXH"
gc_desc_4: .asciz "TWIN STRIKE: 4DMG X2"
gc_desc_5: .asciz "THRUST: 10DMG"
gc_desc_6: .asciz "SCYTHE: 5DMG TO ALL"
gc_desc_7: .asciz "BASTION: 8BLK"
gc_desc_8: .asciz "BRACE: 3BLK, DRAW 1"
gc_desc_9: .asciz "WAR CRY: 2STR"

;; TEMP per-card cost + bytecode (see combat.h.s) — same id order as
;; gc_card_desc/the test hand. Moves to game/cards_data.s with the real
;; catalog.
gc_card_cost: .db 1, 1, 2, 0, 1, 2, 1, 1, 0, 1
gc_card_bytecode:
    .dw gc_bc_0, gc_bc_1, gc_bc_2, gc_bc_3, gc_bc_4
    .dw gc_bc_5, gc_bc_6, gc_bc_7, gc_bc_8, gc_bc_9
gc_bc_0: .db OP_DAMAGE, 6, OP_END                                          ;; Slash
gc_bc_1: .db OP_BLOCK, 5, OP_END                                           ;; Guard
gc_bc_2: .db OP_DAMAGE, 8, OP_APPLY_STATUS, STATUS_VULN, 2, OP_END         ;; Charge
gc_bc_3: .db OP_DAMAGE, 3, OP_EXHAUST, OP_END                              ;; Swift Cut
gc_bc_4: .db OP_DAMAGE_REPEAT, 4, 2, OP_END                                ;; Twin Strike
gc_bc_5: .db OP_DAMAGE, 10, OP_END                                         ;; Thrust
gc_bc_6: .db OP_DAMAGE_ALL, 5, OP_END                                      ;; Scythe (single-target stub for now)
gc_bc_7: .db OP_BLOCK, 8, OP_END                                           ;; Bastion
gc_bc_8: .db OP_BLOCK, 3, OP_DRAW, 1, OP_END                               ;; Brace
gc_bc_9: .db OP_APPLY_STATUS_SELF, STATUS_STR, 2, OP_END                   ;; War Cry

;; HUD text pieces + scratch — see combat.h.s for the row/column layout
gc_hud_sen:  .asciz "NRG:"
gc_hud_s3:   .asciz "/"
gc_hud_buf: .ds 20
gc_piles_s_deck: .asciz "DECK:"
gc_piles_s_disc: .asciz "DSC:"
gc_piles_s_exh:  .asciz "EXH:"
gc_endturn_s:    .asciz "ENTER: END TURN"
gc_play_id:   .db 0
gc_play_cost: .db 0
gc_intent_val:  .db 0
gc_stat_icon:    .db 0
gc_stat_val:      .db 0
gc_stat_x:         .db 0
gc_stat_y:          .db 0
gc_stat_num_y:       .db 0
gc_stat_tens:         .db 0
gc_stat_units:         .db 0
gc_stat_digit:          .db 0
gc_erow_y:      .db 0
gc_erow_x:       .db 0
gc_erow_h:        .db 0
gc_erow_w:         .db 0
gc_erow_chunk:      .db 0
combat_over::  .db 0
combat_encounter_type:: .db 0   ;; NODE_COMBAT/NODE_ELITE/NODE_BOSS — set by
                                 ;; game/app.s before calling game_combat_init

;; TEMP four-enemy catalog (design/enemies.md's level-1 normals/elite/boss) —
;; full catalog + data module (game/enemies_data.s) not built yet. Each
;; enemy's turn is a fixed-cycle intention pattern, indexed by ec_state's
;; turn_index and advanced/wrapped once per gc_run_enemy_turn call. Ids:
;; 0/1=normal (picked at random for NODE_COMBAT), 2=elite (NODE_ELITE),
;; 3=boss (NODE_BOSS) — matches assets/enemies.png's 4 sprite frames, in
;; this same order.
gc_enemy_life: .db 14, 16, 35, 80    ;; Esbirro Oxidado, Limo Acido, Verdugo Novato, El Carcelero
gc_enemy_pattern_len: .db 3, 2, 3, 3
gc_enemy_pattern_table:
    .dw gc_pattern_esbirro, gc_pattern_limo, gc_pattern_elite, gc_pattern_boss
gc_pattern_esbirro:                                ;; Ataca 6 / Ataca 6 / Bloquea 5
    .dw gc_ebc_atk6a, gc_ebc_atk6b, gc_ebc_block5
gc_pattern_limo:                                    ;; Bloquea 6 / Ataca 8
    .dw gc_ebc_block6, gc_ebc_atk8
gc_pattern_elite:                                   ;; Ataca 10 / Ataca 10 / Aplica 3 Debil
    .dw gc_ebc_atk10a, gc_ebc_atk10b, gc_ebc_weak3
gc_pattern_boss:                                    ;; Ataca 12 / Aplica 4 Vulnerable / Ataca 18
    .dw gc_ebc_atk12, gc_ebc_vuln4, gc_ebc_atk18
gc_ebc_atk6a:  .db OP_DAMAGE, 6, OP_END
gc_ebc_atk6b:  .db OP_DAMAGE, 6, OP_END
gc_ebc_block5: .db OP_BLOCK, 5, OP_END
gc_ebc_block6: .db OP_BLOCK, 6, OP_END
gc_ebc_atk8:   .db OP_DAMAGE, 8, OP_END
gc_ebc_atk10a: .db OP_DAMAGE, 10, OP_END
gc_ebc_atk10b: .db OP_DAMAGE, 10, OP_END
gc_ebc_weak3:  .db OP_APPLY_STATUS, STATUS_WEAK, 3, OP_END
gc_ebc_atk12:  .db OP_DAMAGE, 12, OP_END
gc_ebc_vuln4:  .db OP_APPLY_STATUS, STATUS_VULN, 4, OP_END
gc_ebc_atk18:  .db OP_DAMAGE, 18, OP_END
;; TEMP: no return-to-map wiring yet (map->combat transition is still a
;; placeholder, see CLAUDE.md's "what's not built") — combat just freezes
;; here once won/lost.
gc_over_s_victory: .asciz "VICTORY"
gc_over_s_defeat:  .asciz "DEFEATED"

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_combat_init
;;
;;  Zeroes pc_state/ec_state and fills in placeholder starting values.
;;  TEMP: numbers are hardcoded (50 life / 3 energy player, one 20-life
;;  enemy) until the card/enemy catalog data modules exist to supply real
;;  ones — see TECH.md's "Plan de módulos". No turn loop yet.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_combat_init::
    xor a
    ld (combat_over), a               ;; was never reset here — a second fight
                                       ;; inherited the first one's "over" flag
                                       ;; and froze immediately (real bug hit
                                       ;; in testing)
    ld hl, #pc_state
    ld b, #sizeof_pc
    xor a
gci_pc_zero:
    ld (hl), a
    inc hl
    djnz gci_pc_zero

    ld hl, #ec_state
    ld b, #(sizeof_ec * COMBAT_MAX_ENEMIES)
    xor a
gci_ec_zero:
    ld (hl), a
    inc hl
    djnz gci_ec_zero

    ;; placeholder player values
    ld a, #50
    ld (pc_state+pc_life), a
    ld (pc_state+pc_max_life), a
    ld a, #3
    ld (pc_state+pc_energy), a
    ld (pc_state+pc_energy_max), a

    ;; TEMP DIAGNOSTIC (V.067): encounter_type branch bypassed — isolating a
    ;; crash-on-any-card-play bug, see combat.h.s note. Back to V.064's plain
    ;; random pick regardless of combat_encounter_type.
    ld a, #1
    call sys_util_get_random_number   ;; a = 0 or 1
    ld (ec_state+ec_enemy_id), a
    ld hl, #gc_enemy_life
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (ec_state+ec_life), a
    ld (ec_state+ec_max_life), a
    xor a
    ld (ec_state+ec_turn_index), a

    ld a, #1
    ld (combat_enemy_count), a

    ;; starter deck, per DESIGN.md's starting deck: Slash x4 (id0),
    ;; Guard x3 (id1), Charge x1 (id2) — 8 cards total.
    ld hl, #combat_deck
    ld (hl), #0
    inc hl
    ld (hl), #0
    inc hl
    ld (hl), #0
    inc hl
    ld (hl), #0
    inc hl
    ld (hl), #1
    inc hl
    ld (hl), #1
    inc hl
    ld (hl), #1
    inc hl
    ld (hl), #2
    ld a, #COMBAT_DECK_MAX
    ld (combat_deck_count), a
    xor a
    ld (combat_discard_count), a
    ld (combat_exhaust_count), a
    ld (combat_hand_count), a
    ld (combat_hand_sel), a

    call gc_shuffle_deck
    ld b, #COMBAT_DRAW_SIZE
    jp gc_draw_cards

;;-----------------------------------------------------------------
;; gc_shuffle_deck (internal)
;;   Fisher-Yates shuffle of combat_deck[0..combat_deck_count-1].
;;   Modified: AF, BC, DE, HL
gc_shuffle_deck:
    ld a, (combat_deck_count)
    cp #2
    ret c                            ;; 0 or 1 cards: nothing to shuffle
    ld (gc_shuffle_i), a
gcsd_loop:
    ld a, (gc_shuffle_i)
    dec a
    ret z
    ld (gc_shuffle_i), a             ;; i -= 1 (top index still to randomize)
    call sys_util_get_random_number  ;; a(in)=i -> a(out)=j, 0<=j<=i
    ld (gc_shuffle_j), a
    ld a, (gc_shuffle_i)
    ld hl, #combat_deck
    ld e, a
    ld d, #0
    add hl, de                       ;; hl = &deck[i]
    ld a, (hl)
    ld (gc_shuffle_tmp), a
    push hl
    ld a, (gc_shuffle_j)
    ld hl, #combat_deck
    ld e, a
    ld d, #0
    add hl, de                       ;; hl = &deck[j]
    ld a, (hl)
    pop de                           ;; de = &deck[i]
    ld (de), a                       ;; deck[i] = deck[j]
    ld a, (gc_shuffle_tmp)
    ld (hl), a                       ;; deck[j] = old deck[i]
    jr gcsd_loop

;;-----------------------------------------------------------------
;; gc_reshuffle_discard_into_deck (internal)
;;   Moves the whole discard pile into the deck and shuffles it — called by
;;   gc_draw_cards when the deck runs dry, same as StS.
;;   Modified: AF, BC, DE, HL
gc_reshuffle_discard_into_deck:
    ld a, (combat_discard_count)
    ld (combat_deck_count), a
    ld hl, #combat_discard
    ld de, #combat_deck
    ld c, a
    ld b, #0
    ldir
    xor a
    ld (combat_discard_count), a
    jp gc_shuffle_deck

;;-----------------------------------------------------------------
;; gc_draw_cards (internal)
;;   Input: B = how many cards to move from combat_deck into combat_hand
;;   (appended after the current hand). Reshuffles discard into deck when
;;   the deck runs out; stops silently if both are empty.
;;   Modified: AF, BC, DE, HL
gc_draw_cards:
gdc_loop:
    ld a, b
    or a
    ret z
    push bc                           ;; preserve remaining-draw count — gc_reshuffle_discard_into_deck
                                       ;; below clobbers BC via ldir, must survive it
    ld a, (combat_deck_count)
    or a
    jr nz, gdc_have_card
    ld a, (combat_discard_count)
    or a
    jr z, gdc_stop                    ;; nothing left anywhere
    call gc_reshuffle_discard_into_deck
gdc_have_card:
    ld a, (combat_deck_count)
    dec a
    ld (combat_deck_count), a
    ld hl, #combat_deck
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                        ;; a = drawn card id
    ld hl, #combat_hand
    ld d, #0
    push af
    ld a, (combat_hand_count)
    ld e, a
    add hl, de                        ;; hl = &hand[hand_count]
    pop af
    ld (hl), a
    ld a, (combat_hand_count)
    inc a
    ld (combat_hand_count), a
    pop bc
    djnz gdc_loop
    ret
gdc_stop:
    pop bc
    ret

;;-----------------------------------------------------------------
;; gc_discard_card / gc_exhaust_card (internal)
;;   Input: A = card id. Appends it to the discard/exhaust pile.
;;   Modified: AF, BC, DE, HL
gc_discard_card:
    push af
    ld a, (combat_discard_count)
    ld hl, #combat_discard
    ld e, a
    ld d, #0
    add hl, de
    pop af
    ld (hl), a
    ld a, (combat_discard_count)
    inc a
    ld (combat_discard_count), a
    ret

gc_exhaust_card:
    push af
    ld a, (combat_exhaust_count)
    ld hl, #combat_exhaust
    ld e, a
    ld d, #0
    add hl, de
    pop af
    ld (hl), a
    ld a, (combat_exhaust_count)
    inc a
    ld (combat_exhaust_count), a
    ret

;;-----------------------------------------------------------------
;; gc_discard_hand (internal)
;;   Moves every card currently in combat_hand to the discard pile and
;;   empties the hand — called at end of turn (unplayed cards discard).
;;   Modified: AF, BC, DE, HL
gc_discard_hand:
    ld a, (combat_hand_count)
    or a
    ret z
    ld b, a
    ld hl, #combat_hand
gdh_loop:
    ld a, (hl)
    push hl
    push bc
    call gc_discard_card
    pop bc
    pop hl
    inc hl
    djnz gdh_loop
    xor a
    ld (combat_hand_count), a
    ld (combat_hand_sel), a
    ret

;;-----------------------------------------------------------------
;; gc_draw_hand_card_y (internal)
;;   Input: B = index into combat_hand, (gc_hand_y) = y px to draw at
;;   Modified: AF, BC, DE, HL
gc_draw_hand_card_y:
    push bc
    ld l, b
    ld h, #0
    ld de, #combat_hand
    add hl, de
    ld a, (hl)
    ld (gc_card_id), a
    pop bc
    push bc
    ld a, b
    ld h, #COMBAT_HAND_SPACING
    ld e, a
    call sys_util_h_times_e        ;; l = index*spacing
    ld a, l
    add a, #COMBAT_HAND_X
    ld (gc_card_x), a              ;; stash x (bytes) — reused below for the cost label
    ld c, a                        ;; c = x bytes
    ld a, (gc_hand_y)
    ld b, a                        ;; b = y px
    ld de, #0xC000
    call cpct_getScreenPtr_asm     ;; hl = addr
    ex de, hl                      ;; de = dst
    pop bc
    ld a, (gc_card_id)
    ld hl, #_s_cards_00
    ld bc, #(S_CARDS_WIDTH*S_CARDS_HEIGHT)
gcdc_loop:
    or a
    jr z, gcdc_done
    add hl, bc
    dec a
    jr gcdc_loop
gcdc_done:
    ld c, #S_CARDS_WIDTH
    ld b, #S_CARDS_HEIGHT
    call cpct_drawSprite_asm

    ;; cost label, top-left corner of the card — DeckHero's small-digit HUD
    ;; font (sys_text_draw_small_char_number), recoloured to yellow (pen 6 =
    ;; firmware colour 24 in PALETTE0, same pen used for the map selector)
    ld a, (gc_card_id)
    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gc_cost_digit), a

    ld a, (gc_card_x)
    ld c, a
    ld a, (gc_hand_y)
    inc a
    inc a                          ;; 2px lower total, per user direction
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm     ;; hl = addr
    ex de, hl                      ;; de = dst
    ld a, (gc_cost_digit)
    ld b, #6                       ;; pen 6 = bright yellow
    call sys_text_draw_small_char_number
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_render_hand
;;
;;  Draws combat_hand as a fan: left to right so each card covers the
;;  previous one's right edge, then the selected card on top, raised
;;  COMBAT_HAND_RAISE px. Caller clears the screen first.
;;  Modified: AF, BC, DE, HL
;;
game_combat_render_hand::
    ld a, #COMBAT_HAND_Y
    ld (gc_hand_y), a
    xor a
    ld (gc_hand_i), a
gcrh_loop:
    ld a, (gc_hand_i)
    cp #COMBAT_HAND_MAX
    jr nc, gcrh_pass_done
    ld b, a
    ld a, (combat_hand_count)
    cp b
    jr z, gcrh_pass_done            ;; reached the end of the hand
    ld a, (combat_hand_sel)
    cp b
    jr z, gcrh_skip                 ;; selected card: drawn last, on top
    call gc_draw_hand_card_y
gcrh_skip:
    ld a, (gc_hand_i)
    inc a
    ld (gc_hand_i), a
    jr gcrh_loop
gcrh_pass_done:
    ld a, (combat_hand_count)
    or a
    ret z
    ld a, #(COMBAT_HAND_Y-COMBAT_HAND_RAISE)
    ld (gc_hand_y), a
    ld a, (combat_hand_sel)
    ld b, a
    jp gc_draw_hand_card_y

;;-----------------------------------------------------------------
;;
;; game_combat_draw_desc
;;
;;  See combat.h.s.
;;
game_combat_draw_desc::
    ;; blank the previous line first (strings vary in length). Height must be
    ;; FONT_HEIGHT (9), not 8 — an 8px erase left the glyphs' bottom row behind
    ;; on every redraw, which accumulated into garbled-looking overlap after a
    ;; few selection changes (user-reported bug).
    ld b, #COMBAT_DESC_Y
    ld c, #0
    ld d, #9
    ld e, #80
    call gc_erase_row

    ;; combat_hand[combat_hand_sel] -> card id -> gc_card_desc[id] -> stash
    ;; the string pointer in memory (cpct_getScreenPtr_asm below clobbers HL)
    ld a, (combat_hand_sel)
    ld hl, #combat_hand
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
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

    ld b, #COMBAT_DESC_Y
    ld c, #2                        ;; x=2 bytes, per user direction
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl                       ;; de = dst
    ld hl, (gc_desc_ptr)            ;; hl = string
    ld c, #0                        ;; colour index (bright white slot)
    call sys_text_draw_string
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_draw_actors
;;
;;  See combat.h.s.
;;
game_combat_draw_actors::
    ld b, #PLAYER_Y
    ld c, #PLAYER_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_player_0
    ld c, #S_ACTOR_WIDTH
    ld b, #S_ACTOR_HEIGHT
    call cpct_drawSprite_asm

    ld a, (ec_state+ec_enemy_id)
    ld hl, #_s_enemies_0
    ld bc, #(S_ACTOR_WIDTH*S_ACTOR_HEIGHT)
gcda_loop:
    or a
    jr z, gcda_done
    add hl, bc
    dec a
    jr gcda_loop
gcda_done:
    ld b, #ENEMY_Y
    ld c, #ENEMY_X
    push hl
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop hl
    ld c, #S_ACTOR_WIDTH
    ld b, #S_ACTOR_HEIGHT
    call cpct_drawSprite_asm
    ret

;;-----------------------------------------------------------------
;; gc_erase_row (internal)
;;   Blacks out a B=y, C=x, D=height, E=width (bytes) rectangle, split into
;;   chunks of <=32 bytes. cpct_drawSolidBox_asm's width parameter MUST be
;;   in [1-64] — it self-modifies a 64-entry unrolled-copy jump table, so a
;;   width of 80 (a whole screen row) silently corrupts the draw instead of
;;   erasing it. This was the real cause of the "cards/text don't erase"
;;   bug (every full-width erase in this file used width=80).
;;   Modified: AF, BC, DE, HL
gc_erase_row:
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
;; gc_erase_hand_area (internal)
;;   Blanks just the hand + status-line region (cards overlap in a fan, so a
;;   per-card erase would need clipping; this windowed erase avoids touching
;;   the actors/HUD above it instead of a full-screen clear).
;;   Modified: AF, BC, DE, HL
gc_erase_hand_area:
    ld b, #104                      ;; just below the icon-badge row (86-101) —
                                     ;; starting at 100 clipped its bottom few
                                     ;; px on every card move (user-reported)
    ld c, #0
    ld d, #70                       ;; ends at 174 — the fan + desc line only.
                                     ;; Used to reach the pile counters (176)
                                     ;; too, forcing a pointless erase+redraw
                                     ;; of DECK/DSC/EXH on every card move even
                                     ;; though only playing a card or ending
                                     ;; the turn actually changes those counts
                                     ;; (user-reported waste). game_combat_
                                     ;; draw_piles now self-erases instead, so
                                     ;; it's only called where counts change.
    ld e, #80
    jp gc_erase_row

;;-----------------------------------------------------------------
;; gc_hand_redraw (internal)
;;   Repaints only the hand + status-line region after a selection change —
;;   actors/HUD above it are untouched, no full-screen clear.
;;   Modified: AF, BC, DE, HL
gc_hand_redraw:
    call gc_erase_hand_area
    call game_combat_render_hand
    jp game_combat_draw_desc              ;; piles don't change on plain nav —
                                           ;; see game_combat_draw_piles, only
                                           ;; called where counts actually move

;;-----------------------------------------------------------------
;; game_combat_hand_prev / game_combat_hand_next
;;   Cycle combat_hand_sel (wraps), then gc_hand_redraw.
;;   Modified: AF, BC, DE, HL
game_combat_hand_prev::
    ld a, (combat_hand_count)
    or a
    ret z
    ld a, (combat_hand_sel)
    or a
    jr nz, gchp_dec
    ld a, (combat_hand_count)
    dec a
    jr gchp_store
gchp_dec:
    dec a
gchp_store:
    ld (combat_hand_sel), a
    jp gc_hand_redraw

game_combat_hand_next::
    ld a, (combat_hand_count)
    or a
    ret z
    ld hl, #combat_hand_count
    ld a, (combat_hand_sel)
    inc a
    cp (hl)
    jr c, gchn_store
    xor a
gchn_store:
    ld (combat_hand_sel), a
    jp gc_hand_redraw

gc_hand_key_actions:
    .dw Key_CursorLeft,  game_combat_hand_prev
    .dw Key_CursorRight, game_combat_hand_next
    .dw Key_Space,       game_combat_play_selected
    .dw Key_Return,      game_combat_end_turn   ;; big alphanumeric ENTER key
    .dw 0                                       ;; TEMP: Key_Enter binding
                                                 ;; removed — testing whether
                                                 ;; double-dispatch (both
                                                 ;; Return AND Enter matching
                                                 ;; the same physical press)
                                                 ;; was behind the freeze-on-
                                                 ;; defeat bug

;;-----------------------------------------------------------------
;; gc_check_end (internal)
;;   Sets combat_over + shows VICTORIA/DERROTA if either side is at 0 life.
;;   Modified: AF, BC, DE, HL
gc_check_end:
    ld a, (ec_state+ec_life)
    or a
    jr z, gcce_victory
    ld a, (pc_state+pc_life)
    or a
    jr z, gcce_defeat
    ret
gcce_victory:
    ld a, #1
    ld (combat_over), a
    ld hl, #gc_over_s_victory
    jr gcce_show
gcce_defeat:
    ld a, #1
    ld (combat_over), a
    ld hl, #gc_over_s_defeat
gcce_show:
    ld (gc_desc_ptr), hl
    ld b, #COMBAT_DESC_Y
    ld c, #0
    ld d, #9
    ld e, #80
    call gc_erase_row
    ld b, #COMBAT_DESC_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (gc_desc_ptr)
    ld c, #0
    call sys_text_draw_string
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_hand_update
;;
;;  See combat.h.s.
;;
game_combat_hand_update::
    ld a, (combat_over)
    or a
    ret nz                           ;; frozen: won/lost, no more input this increment

    ld a, (gc_hand_input_locked)
    or a
    jr z, gchu_check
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
    ld hl, #Key_Return
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_Enter
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (gc_hand_input_locked), a
    ret
gchu_check:
    ld iy, #gc_hand_key_actions
    call sys_input_generic_update
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr nz, gchu_lock
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr nz, gchu_lock
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    jr nz, gchu_lock
    ld hl, #Key_Return
    call cpct_isKeyPressed_asm
    or a
    jr nz, gchu_lock
    ld hl, #Key_Enter
    call cpct_isKeyPressed_asm
    or a
    ret z
gchu_lock:
    ld a, #1
    ld (gc_hand_input_locked), a
    ret

;;-----------------------------------------------------------------
;; gc_num2asc (internal)
;;   Input:  A = value (0-99), DE = dest ptr
;;   Output: DE advanced past the written ASCII digit(s), not null-terminated
;;   Modified: AF, BC
gc_num2asc:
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
;; gc_draw_status_icon (internal)
;;   Draws one status badge: icon on top (plain, opaque — DeckHero's own
;;   icons aren't masked either, so it's self-erasing), its value in the
;;   small-digit font directly below (1 or 2 digits — erased first, since
;;   the digit draw IS masked/transparent and a shrinking value would
;;   otherwise leave a stray old digit behind).
;;   Input: A = icon index (ICON_* in config.h.s), D = value (0-99),
;;          B = y (icon top), C = x (bytes)
;;   Modified: AF, BC, DE, HL
gc_draw_status_icon:
    ld (gc_stat_icon), a
    ld a, d
    ld (gc_stat_val), a
    ld a, b
    ld (gc_stat_y), a
    ld a, c
    ld (gc_stat_x), a

    ld de, #0xC000
    call cpct_getScreenPtr_asm      ;; hl = addr (uses the b,c set by caller)
    ex de, hl                       ;; de = dst
    ld hl, #_s_small_icons_00
    ld a, (gc_stat_icon)
    ld bc, #(S_SMALL_ICONS_WIDTH*S_SMALL_ICONS_HEIGHT)
gdsi_loop:
    or a
    jr z, gdsi_done
    add hl, bc
    dec a
    jr gdsi_loop
gdsi_done:
    ld c, #S_SMALL_ICONS_WIDTH
    ld b, #S_SMALL_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld a, (gc_stat_y)
    add a, #S_SMALL_ICONS_HEIGHT
    ld (gc_stat_num_y), a
    ld b, a
    ld a, (gc_stat_x)
    ld c, a
    ld d, #S_SMALL_NUMBERS_HEIGHT
    ld e, #8                        ;; room for 2 digits + margin
    call gc_erase_row

    ;; decompose value into tens/units (0 tens omitted, single digit)
    ld a, (gc_stat_val)
    ld (gc_stat_units), a
    xor a
    ld (gc_stat_tens), a
gdsi_tens_loop:
    ld a, (gc_stat_units)
    cp #10
    jr c, gdsi_tens_done
    sub #10
    ld (gc_stat_units), a
    ld a, (gc_stat_tens)
    inc a
    ld (gc_stat_tens), a
    jr gdsi_tens_loop
gdsi_tens_done:
    ld a, (gc_stat_tens)
    or a
    jr z, gdsi_units_only

    ld a, (gc_stat_tens)
    ld b, #15                       ;; pen 15 = white — status-icon numbers,
    call gc_draw_small_digit_at     ;; per user direction (card cost stays
                                     ;; yellow, pen 6, see gc_draw_hand_card_y)
    ld a, (gc_stat_x)
    add a, #S_SMALL_NUMBERS_WIDTH
    ld (gc_stat_x), a               ;; units digit goes one digit-width right
gdsi_units_only:
    ld a, (gc_stat_units)
    ld b, #15
    call gc_draw_small_digit_at
    ret

;;-----------------------------------------------------------------
;; gc_draw_small_digit_at (internal)
;;   Input: A = digit (0-9), B = colour. Reads (gc_stat_x),(gc_stat_num_y)
;;   for position. Modified: AF, BC, DE, HL
gc_draw_small_digit_at:
    ld (gc_stat_digit), a
    push bc
    ld a, (gc_stat_num_y)
    ld b, a
    ld a, (gc_stat_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    pop bc
    ld a, (gc_stat_digit)
    call sys_text_draw_small_char_number
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_draw_hud
;;
;;  TEMP ROLLBACK (V.069): back to plain text ("HP:xx"/"BLK:xx"), the exact
;;  shape this was before the V.061 icon-badge redesign. Playing ANY card
;;  (confirmed even plain Slash, no status effects) reset the emulator from
;;  V.065 through V.068 -- bisecting the map-integration changes did not fix
;;  it, so gc_draw_status_icon (icon-badge HUD/intention, see combat.h.s) is
;;  now the suspect instead. This text-only version is the last one actually
;;  proven stable across many full play sessions. Re-diagnose
;;  gc_draw_status_icon before restoring it.
;;  Modified: AF, BC, DE, HL
;;
game_combat_draw_hud::
    ld a, (pc_state+pc_life)
    ld d, a
    ld a, #ICON_LIFE
    ld b, #COMBAT_HUD_Y
    ld c, #PLAYER_X
    call gc_draw_status_icon

    ld a, (pc_state+pc_block)
    ld d, a
    ld a, #ICON_SHIELD
    ld b, #COMBAT_HUD_Y
    ld c, #(PLAYER_X+5)
    call gc_draw_status_icon

    ld a, (pc_state+pc_status_str)
    or a
    jr z, gchud_no_pstr
    ld d, a
    ld a, #ICON_FORCE
    ld b, #COMBAT_HUD_Y
    ld c, #(PLAYER_X+10)
    call gc_draw_status_icon
gchud_no_pstr:

    ld a, (pc_state+pc_status_dex)
    or a
    jr z, gchud_no_pdex
    ld d, a
    ld a, #ICON_DEXTERITY
    ld b, #COMBAT_HUD_Y
    ld c, #(PLAYER_X+15)
    call gc_draw_status_icon
gchud_no_pdex:

    ld a, (pc_state+pc_status_weak)
    or a
    jr z, gchud_no_pweak
    ld d, a
    ld a, #ICON_WEAK
    ld b, #COMBAT_HUD_Y
    ld c, #(PLAYER_X+20)
    call gc_draw_status_icon
gchud_no_pweak:

    ld a, (ec_state+ec_life)
    ld d, a
    ld a, #ICON_LIFE
    ld b, #COMBAT_HUD_Y
    ld c, #ENEMY_X
    call gc_draw_status_icon

    ld a, (ec_state+ec_block)
    ld d, a
    ld a, #ICON_SHIELD
    ld b, #COMBAT_HUD_Y
    ld c, #(ENEMY_X+5)
    call gc_draw_status_icon

    ld a, (ec_state+ec_status_vuln)
    or a
    jr z, gchud_no_evuln
    ld d, a
    ld a, #ICON_VULNERABLE
    ld b, #COMBAT_HUD_Y
    ld c, #(ENEMY_X+10)
    call gc_draw_status_icon
gchud_no_evuln:

    ld a, (ec_state+ec_status_poison)
    or a
    jr z, gchud_no_epoison
    ld d, a
    ld a, #ICON_POISON
    ld b, #COMBAT_HUD_Y
    ld c, #(ENEMY_X+15)
    call gc_draw_status_icon
gchud_no_epoison:
    ret

;;-----------------------------------------------------------------
;; gc_remove_selected_card (internal)
;;   Shifts combat_hand left over combat_hand_sel, decrements
;;   combat_hand_count, clamps combat_hand_sel into range.
;;   Modified: AF, BC, DE, HL
gc_remove_selected_card:
    ld a, (combat_hand_count)
    dec a
    ld (combat_hand_count), a
    ld b, a                         ;; b = new count
    ld a, (combat_hand_sel)
    ld c, a                         ;; c = i, starting at sel
grsc_loop:
    ld a, c
    cp b
    jr nc, grsc_shift_done
    push bc
    ld hl, #combat_hand
    ld e, c
    ld d, #0
    add hl, de
    inc hl
    ld a, (hl)
    dec hl
    ld (hl), a
    pop bc
    inc c
    jr grsc_loop
grsc_shift_done:
    ld a, (combat_hand_count)
    or a
    jr nz, grsc_have_cards
    xor a
    ld (combat_hand_sel), a
    ret
grsc_have_cards:
    ld b, a
    ld a, (combat_hand_sel)
    cp b
    ret c
    ld a, b
    dec a
    ld (combat_hand_sel), a
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_play_selected
;;
;;  Plays combat_hand[combat_hand_sel] against ec_state (enemy slot 0) if
;;  pc_state has enough energy: subtracts the cost, runs the card's bytecode,
;;  removes it from the hand, redraws. No-op (silently) if energy is short —
;;  no discard pile, end-turn, or enemy AI yet, see combat.h.s.
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_combat_play_selected::
    ld a, (combat_hand_count)
    or a
    ret z

    ld a, (combat_hand_sel)
    ld hl, #combat_hand
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gc_play_id), a

    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gc_play_cost), a

    ld a, (pc_state+pc_energy)
    ld hl, #gc_play_cost
    cp (hl)
    ret c                            ;; not enough energy: no-op

    sub (hl)
    ld (pc_state+pc_energy), a

    ld a, (gc_play_id)
    add a, a                         ;; *2, word table
    ld hl, #gc_card_bytecode
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                        ;; hl = bytecode
    ld ix, #pc_state
    ld iy, #ec_state
    call sys_bytecode_run

    ld a, (sys_bytecode_exhaust)
    or a
    jr z, gcps_discard
    ld a, (gc_play_id)
    call gc_exhaust_card
    jr gcps_removed
gcps_discard:
    ld a, (gc_play_id)
    call gc_discard_card
gcps_removed:
    call gc_remove_selected_card
    call gc_check_end
    ld a, (combat_over)
    or a
    ret nz                            ;; card just won the fight: leave the VICTORIA message up

    call gc_erase_hand_area
    call game_combat_render_hand
    call game_combat_draw_desc
    call game_combat_draw_piles
    jp game_combat_draw_hud

;;-----------------------------------------------------------------
;; gc_run_enemy_turn (internal)
;;   Runs ec_state's current pattern step against pc_state, then advances
;;   ec_state's turn_index, wrapping at that enemy's pattern length.
;;   Modified: AF, BC, DE, HL, IX, IY
gc_run_enemy_turn:
    ld a, (ec_state+ec_enemy_id)
    add a, a                          ;; *2, word table
    ld hl, #gc_enemy_pattern_table
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                        ;; de = this enemy's pattern array

    ld a, (ec_state+ec_turn_index)
    add a, a                          ;; *2, word entries
    ld l, a
    ld h, #0
    add hl, de                        ;; hl = &pattern[turn_index]
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                         ;; hl = bytecode for this step
    ld ix, #ec_state
    ld iy, #pc_state
    call sys_bytecode_run

    ld a, (ec_state+ec_enemy_id)
    ld hl, #gc_enemy_pattern_len
    ld e, a
    ld d, #0
    add hl, de
    ld b, (hl)                        ;; b = pattern length for this enemy
    ld a, (ec_state+ec_turn_index)
    inc a
    cp b
    jr c, gret_store
    xor a
gret_store:
    ld (ec_state+ec_turn_index), a
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_draw_intention
;;
;;  See combat.h.s.
;;
game_combat_draw_intention::
    ld a, (ec_state+ec_enemy_id)
    add a, a
    ld hl, #gc_enemy_pattern_table
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                        ;; de = this enemy's pattern array

    ld a, (ec_state+ec_turn_index)
    add a, a
    ld l, a
    ld h, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                         ;; hl = bytecode for the upcoming step

    ld a, (hl)                        ;; opcode
    inc hl
    ld b, (hl)                        ;; operand value (OP_DAMAGE/OP_BLOCK both op,val,END)
    cp #OP_DAMAGE
    jr z, gdi_atk
    cp #OP_BLOCK
    jr z, gdi_blk
    ret                                ;; other opcodes not shown yet (patterns don't use them)
gdi_atk:
    ld a, b
    ld (gc_intent_val), a
    ld a, #ICON_ATTACK
    jr gdi_build
gdi_blk:
    ld a, b
    ld (gc_intent_val), a
    ld a, #ICON_SHIELD
gdi_build:
    ld (gc_stat_icon), a

    ld b, #COMBAT_INTENT_Y
    ld c, #ENEMY_X
    ld d, #10
    ld e, #20
    call gc_erase_row

    ld b, #COMBAT_INTENT_Y
    ld c, #ENEMY_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_small_icons_00
    ld a, (gc_stat_icon)
    ld bc, #(S_SMALL_ICONS_WIDTH*S_SMALL_ICONS_HEIGHT)
gdi_icon_loop:
    or a
    jr z, gdi_icon_done
    add hl, bc
    dec a
    jr gdi_icon_loop
gdi_icon_done:
    ld c, #S_SMALL_ICONS_WIDTH
    ld b, #S_SMALL_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld b, #COMBAT_INTENT_Y
    ld c, #(ENEMY_X+S_SMALL_ICONS_WIDTH)
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld a, (gc_intent_val)             ;; TEMP: single digit only -- every
    ld b, #15                         ;; current enemy pattern value is <10
    call sys_text_draw_small_char_number
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_end_turn
;;
;;  See combat.h.s.
;;
game_combat_end_turn::
    ld a, (combat_over)
    or a
    ret nz                            ;; already over — guards against a
                                       ;; double-fire if two keys both map to
                                       ;; this action in gc_hand_key_actions
                                       ;; (sys_input_generic_update fires every
                                       ;; pressed key's handler, not just the
                                       ;; first match)

    xor a
    ld (ec_state+ec_block), a         ;; enemy's block resets at the START of
                                       ;; its own turn — must happen BEFORE it
                                       ;; acts, not after (was wiping out any
                                       ;; block the enemy's own turn just gave
                                       ;; it, e.g. Limo Acido's "Bloquea 6"
                                       ;; step — user-reported bug)
    call gc_run_enemy_turn

    xor a
    ld (pc_state+pc_block), a         ;; player's block resets at the start of
                                       ;; THEIR next turn — after protecting
                                       ;; against the attack that just landed
    ld a, (pc_state+pc_energy_max)
    ld (pc_state+pc_energy), a

    call gc_check_end
    ld a, (combat_over)
    or a
    ret nz                            ;; the enemy's attack finished the player off

    call gc_discard_hand
    ld b, #COMBAT_DRAW_SIZE
    call gc_draw_cards

    call gc_erase_hand_area
    call game_combat_render_hand
    call game_combat_draw_desc
    call game_combat_draw_piles
    call game_combat_draw_intention   ;; turn_index just advanced: show the new upcoming move
    jp game_combat_draw_hud

;;-----------------------------------------------------------------
;;
;; game_combat_draw_piles
;;
;;  See combat.h.s.
;;
game_combat_draw_piles::
    ld b, #COMBAT_PILES_Y            ;; self-erasing (no longer covered by
    ld c, #2                          ;; gc_erase_hand_area) — only called
    ld d, #9                          ;; where a count actually changes, not
    ld e, #16                         ;; on every card-selection move
    call gc_erase_row
    ld hl, #gc_piles_s_deck
    ld de, #gc_hud_buf
    call sys_text_str_copy
    ld a, (combat_deck_count)
    call gc_num2asc
    xor a
    ld (de), a
    ld b, #COMBAT_PILES_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string

    ld b, #COMBAT_PILES_Y
    ld c, #20
    ld d, #9
    ld e, #18
    call gc_erase_row
    ld hl, #gc_piles_s_disc
    ld de, #gc_hud_buf
    call sys_text_str_copy
    ld a, (combat_discard_count)
    call gc_num2asc
    xor a
    ld (de), a
    ld b, #COMBAT_PILES_Y
    ld c, #20
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string

    ld b, #COMBAT_PILES_Y
    ld c, #38
    ld d, #9
    ld e, #18
    call gc_erase_row
    ld hl, #gc_piles_s_exh
    ld de, #gc_hud_buf
    call sys_text_str_copy
    ld a, (combat_exhaust_count)
    call gc_num2asc
    xor a
    ld (de), a
    ld b, #COMBAT_PILES_Y
    ld c, #38
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string

    ld b, #COMBAT_PILES_Y
    ld c, #57
    ld d, #9
    ld e, #23
    call gc_erase_row
    ld hl, #gc_hud_sen
    ld de, #gc_hud_buf
    call sys_text_str_copy
    ld a, (pc_state+pc_energy)
    call gc_num2asc
    ld hl, #gc_hud_s3
    call sys_text_str_copy
    ld a, (pc_state+pc_energy_max)
    call gc_num2asc
    xor a
    ld (de), a
    ld b, #COMBAT_PILES_Y
    ld c, #57
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_draw_endturn_hint
;;
;;  See combat.h.s. Static text, call once (combat entry) — nothing ever
;;  redraws over this row, no need to repeat it on every hand redraw.
;;  Modified: AF, BC, DE, HL
;;
game_combat_draw_endturn_hint::
    ld b, #COMBAT_ENDTURN_Y
    ld c, #2
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_endturn_s
    ld c, #0
    call sys_text_draw_string
    ret
