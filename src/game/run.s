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

.module game_run

.include "cpctelera.h.s"
.include "game/run.h.s"
.include "game/cards_data.h.s"   ;; CARD_UPGRADED_BIT
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

run_gold::       .dw 0
run_level::      .db 1    ;; 1-3 per DESIGN.md — level progression isn't
                           ;; built yet (single map only), so this always
                           ;; reads 1 for now; kept so the top bar and
                           ;; future save format already have somewhere
                           ;; real to read/write it from
run_deck::       .ds RUN_DECK_MAX
run_deck_count:: .db 0
grac_card_id:    .db 0

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_run_init_new
;;
;;  Resets run state for a brand new run: 0 gold, starter deck (DESIGN.md —
;;  Slash x4/id0, Guard x3/id1, Charge x1/id2, 8 cards). Call once at boot
;;  and at every "start over" point (defeat, abandon combat).
;;  TEMP: the Charge card starts upgraded (CARD_UPGRADED_BIT set) purely so
;;  the yellow overlay (gc_draw_card, game/combat.s) has something to show
;;  in an emulator right now — remove once the real upgrade source (rest
;;  node / reward roll) lands and sets the bit itself.
;;  Input:
;;  Output:
;;  Modified: AF, HL
;;
game_run_init_new::
    xor a
    ld (run_gold), a
    ld (run_gold+1), a
    ld a, #1
    ld (run_level), a

    ld hl, #run_deck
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
    ld (hl), #(2 | CARD_UPGRADED_BIT)  ;; TEMP: Charge starts upgraded, see above
    ld a, #8
    ld (run_deck_count), a
    ret

;;-----------------------------------------------------------------
;;
;; game_run_add_gold
;;
;;  Input:  HL = amount to add
;;  Output:
;;  Modified: AF, DE, HL
;;
game_run_add_gold::
    ld de, (run_gold)
    add hl, de
    ld (run_gold), hl
    ret

;;-----------------------------------------------------------------
;;
;; game_run_add_card
;;
;;  Appends a card id to the run's real deck. Silently drops it if the
;;  deck is already at RUN_DECK_MAX — shouldn't happen given DESIGN.md's
;;  ~40-card pool and a 3-level run, but no room to grow past this array's
;;  fixed size either way.
;;  Input:  A = card id
;;  Output: carry set if the deck was full (card NOT added)
;;  Modified: AF, DE, HL
;;
game_run_add_card::
    ld (grac_card_id), a
    ld a, (run_deck_count)
    cp #RUN_DECK_MAX
    jr nc, grac_full
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de                     ;; hl = run_deck + current count
    ld a, (grac_card_id)
    ld (hl), a
    ld a, (run_deck_count)
    inc a
    ld (run_deck_count), a
    or a                            ;; clear carry: success
    ret
grac_full:
    scf
    ret

;;-----------------------------------------------------------------
;;
;; game_run_copy_deck_to_combat
;;
;;  Copies run_deck into combat.s's combat_deck (and run_deck_count into
;;  combat_deck_count) — called from game_combat_init at the start of
;;  every fight, replacing the old hardcoded-test-deck setup.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_run_copy_deck_to_combat::
    ld hl, #run_deck
    ld de, #combat_deck
    ld a, (run_deck_count)
    ld (combat_deck_count), a
    ld b, #0
    ld c, a
    ldir
    ret
