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
.include "game/combat.h.s"   ;; sizeof_pc / pc_life / pc_max_life — pc_state lives here
.include "game/potions_data.h.s"   ;; POTION_EMPTY / POTION_INVENTORY_MAX
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

;; Player HP/status for the current run. The `pc` struct is defined in
;; combat.h.s (its 8-byte cbt prefix is what sys_bytecode_run walks), but
;; life/max_life persist across the whole run (rest heals it, events damage
;; it) — it is run state, not combat state, so it is allocated here so
;; game/combat.s can page out as an overlay without taking the player with
;; it. game_combat_init still (re)initialises it each fight.
pc_state::            .ds sizeof_pc

run_gold::       .dw 0
run_level::      .db 1    ;; 1-3 per DESIGN.md — level progression isn't
                           ;; built yet (single map only), so this always
                           ;; reads 1 for now; kept so the top bar and
                           ;; future save format already have somewhere
                           ;; real to read/write it from
run_deck::       .ds RUN_DECK_MAX
run_deck_count:: .db 0
run_market_removes:: .db 0    ;; how many "remove card" purchases made so
                                ;; far this run — game/market.s's removal
                                ;; price scales with this (DESIGN.md:
                                ;; "eliminar carta ~40, creciente cada uso")
run_potions::       .ds POTION_INVENTORY_MAX   ;; POTION_EMPTY = no potion in that slot
run_potion_count::  .db 0
grap_potion_id:  .db 0
grrp_idx:        .db 0
grac_card_id:    .db 0
grrc_idx:        .db 0

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; game_run_init_new
;;
;;  Resets run state for a brand new run: 0 gold, starter deck (DESIGN.md —
;;  Slash x4/id0, Guard x3/id1, Charge x1/id2, 8 cards, all unupgraded).
;;  Call once at boot and at every "start over" point (defeat, abandon
;;  combat).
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
    ld (hl), #2
    ld a, #8
    ld (run_deck_count), a

    ld hl, #run_potions
    ld (hl), #POTION_EMPTY
    inc hl
    ld (hl), #POTION_EMPTY
    inc hl
    ld (hl), #POTION_EMPTY
    xor a
    ld (run_potion_count), a

    xor a
    ld (run_market_removes), a

    ;; Fresh run = full HP. Zero pc_state's life/max_life so the map HUD
    ;; (game_combat_draw_topbar reads pc_state+pc_life) shows 50/50 before
    ;; the first fight, and abandoning a fight with HP left no longer
    ;; carries that HP into the new run. game_combat_init still (re)applies
    ;; PC_START_LIFE on its own fresh-run path.
    ld a, #PC_START_LIFE
    ld (pc_state+pc_life), a
    ld (pc_state+pc_max_life), a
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
;; game_run_add_potion
;;
;;  Appends a potion id to the first POTION_EMPTY slot. Mirrors
;;  game_run_add_card exactly, but over a fixed 3-slot array with
;;  sentinel-marked empties instead of a count-terminated list — a potion
;;  can be removed from the MIDDLE (game_run_remove_potion), unlike the
;;  deck which never removes mid-run except via the market's own shift-left
;;  helper, so "first empty slot" is the simplest correct placement rule.
;;  Input:  A = potion id
;;  Output: carry set if the inventory was full (potion NOT added)
;;  Modified: AF, BC, HL
;;
game_run_add_potion::
    ld (grap_potion_id), a
    ld hl, #run_potions
    ld b, #POTION_INVENTORY_MAX
grap_scan:
    ld a, (hl)
    cp #POTION_EMPTY
    jr z, grap_found
    inc hl
    djnz grap_scan
    scf
    ret
grap_found:
    ld a, (grap_potion_id)
    ld (hl), a
    ld a, (run_potion_count)
    inc a
    ld (run_potion_count), a
    or a
    ret

;;-----------------------------------------------------------------
;;
;; game_run_remove_potion
;;
;;  Sets run_potions[A] back to POTION_EMPTY (a potion is USED, not
;;  shifted like a removed card — the other two slots don't move).
;;  Input:  A = index into run_potions (0..POTION_INVENTORY_MAX-1)
;;  Output: -
;;  Modified: AF, BC, HL
;;
game_run_remove_potion::
    ld (grrp_idx), a
    ld hl, #run_potions
    ld a, (grrp_idx)
    or a
    jr z, grrp_at
    ld b, a
grrp_advance:
    inc hl
    djnz grrp_advance
grrp_at:
    ld a, (hl)
    cp #POTION_EMPTY  ;; guard: a caller with a stale index (whole-branch
                      ;; review finding, see combat.s's gc_potion_confirm)
                      ;; must not desync run_potion_count below the real
                      ;; occupied-slot count -- that would permanently
                      ;; disable post-combat drop rolls (app.s compares
                      ;; run_potion_count against POTION_INVENTORY_MAX).
    ret z
    ld (hl), #POTION_EMPTY
    ld a, (run_potion_count)
    dec a
    ld (run_potion_count), a
    ret

;;-----------------------------------------------------------------
;;
;; game_run_remove_card
;;
;;  Removes the card at run_deck[A] (an INDEX, not a card id) by shifting
;;  every following entry left one slot (ldir), then decrements run_deck_
;;  count. Used by game/market.s's "remove card" service — no bounds check
;;  against a minimum deck size here, that's the caller's job (market.s
;;  refuses to offer the service once run_deck_count is too low).
;;  Input:  A = index into run_deck (0..run_deck_count-1)
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_run_remove_card::
    ld (grrc_idx), a
    ld hl, #run_deck
    ld e, a
    ld d, #0
    add hl, de                     ;; hl = &run_deck[idx] (the slot to drop)
    ld d, h
    ld e, l
    inc de                         ;; de = &run_deck[idx+1] (copy source)
    ex de, hl                      ;; ldir needs HL=source, DE=dest — hl was
                                     ;; the dest slot, de the source above,
                                     ;; swap them into the right registers

    ld a, (run_deck_count)
    ld b, a
    ld a, (grrc_idx)
    sub b
    neg                             ;; a = run_deck_count - idx
    dec a                           ;; a = how many entries follow idx
    ld c, a
    ld b, #0
    ld a, c
    or a
    jr z, grrc_no_shift             ;; removing the LAST slot: nothing
                                     ;; follows it — LDIR with BC=0 would
                                     ;; wrap to a 65536-byte copy instead of
                                     ;; a no-op, must skip it entirely
    ldir                            ;; shift them all one slot left
grrc_no_shift:

    ld a, (run_deck_count)
    dec a
    ld (run_deck_count), a
    ret

