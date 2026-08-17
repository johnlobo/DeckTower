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

;;==============================================================================
;;  game/combat.h.s — combat state (structs + variables only, this increment)
;;
;;  Per TECH.md's "Estructuras de datos". Both structs start with the same
;;  8-byte cbt prefix (sys/bytecode.h.s) — life, max_life, block, and the five
;;  status bytes — so sys_bytecode_run can read/write either one through IX/IY
;;  without knowing which side it's pointing at. Fields after the prefix are
;;  side-specific and only ever touched by opcodes that only appear on that
;;  side (OP_GAIN_ENERGY/OP_DRAW are player-only, by construction).
;;
;;  This first pass only defines the structs, allocates pc_state/ec_state, and
;;  gives them starting values (game_combat_init). No turn loop yet — that's
;;  the next increment.
;;==============================================================================

.include "sys/bytecode.h.s"

;;------------------------------------------------------------------------------
;; Player-in-combat struct — cbt prefix (life/max_life/block/status x5) at
;; offsets 0-7, then energy/energy_max/powers_active. PC_ENERGY_OFFSET (from
;; bytecode.h.s) must equal pc_energy for OP_GAIN_ENERGY to hit the right byte.
;;------------------------------------------------------------------------------
BeginStruct pc
Field pc, life          , 1   ;; = cbt_life
Field pc, max_life       , 1   ;; = cbt_max_life
Field pc, block          , 1   ;; = cbt_block
Field pc, status_poison  , 1
Field pc, status_weak    , 1
Field pc, status_vuln    , 1
Field pc, status_str     , 1
Field pc, status_dex     , 1   ;; end of the 8-byte cbt prefix
Field pc, energy         , 1   ;; = PC_ENERGY_OFFSET
Field pc, energy_max     , 1
Field pc, powers_active  , 1   ;; bitmask, up to 8 simultaneous Power cards (not used yet)
EndStruct pc

;;------------------------------------------------------------------------------
;; Enemy-in-combat struct — same cbt prefix, then which catalog entry this is
;; and where it is in its own turn-pattern cycle (design/enemies.md).
;;------------------------------------------------------------------------------
BeginStruct ec
Field ec, life          , 1
Field ec, max_life       , 1
Field ec, block          , 1
Field ec, status_poison  , 1
Field ec, status_weak     , 1
Field ec, status_vuln     , 1
Field ec, status_str      , 1
Field ec, status_dex      , 1   ;; end of the 8-byte cbt prefix (unused by any enemy yet, must still exist)
Field ec, enemy_id        , 1   ;; index into the (not yet built) enemy catalog
Field ec, turn_index      , 1   ;; current position in that enemy's turn cycle
EndStruct ec

COMBAT_MAX_ENEMIES = 3   ;; TECH.md: 1 for normal fights, up to 3 for elite/boss with escorts

;;------------------------------------------------------------------------------
;; Hand rendering (fan layout, per user direction — same trick as DeckHero:
;; draw left-to-right so each card's left edge covers the previous card's
;; right edge; the selected card is drawn last, on top, raised a few pixels).
;;------------------------------------------------------------------------------
S_CARDS_WIDTH  = 8    ;; bytes (16px, mode 0)
S_CARDS_HEIGHT = 41   ;; px

;;------------------------------------------------------------------------------
;; Real deck/draw/discard/exhaust piles (per DESIGN.md — starting deck of 8
;; cards: Slash x4 (id0), Guard x3 (id1), Charge x1 (id2); 5-card hand).
;; Total cards across deck+hand+discard+exhaust is always
;; COMBAT_DECK_MAX (8) — nothing is created or destroyed, only moved between
;; piles, so 8 is a safe capacity for all three arrays.
;;------------------------------------------------------------------------------
COMBAT_DECK_MAX  = 8
COMBAT_DRAW_SIZE = 5
COMBAT_PILES_Y = 176   ;; px, tiny draw/discard/exhaust-pile counters below the desc line
COMBAT_ENDTURN_Y = 186 ;; px, static "ENTER: END TURN" hint, near the bottom edge
COMBAT_INTENT_Y = 35   ;; px, enemy's upcoming pattern step, just above its sprite

COMBAT_HAND_MAX     = 10
COMBAT_HAND_X       = 9    ;; bytes, left edge of leftmost card (centers 10-card fan on 80-byte screen)
COMBAT_HAND_Y        = 110  ;; px, top edge of an unselected card
COMBAT_HAND_SPACING = 6    ;; bytes between consecutive card starts (< width = overlap)
COMBAT_HAND_RAISE   = 5    ;; px the selected card is drawn higher than the rest
CARD_EMPTY = 0xff

;;------------------------------------------------------------------------------
;; Hand navigation + status line (Left/Right cycles combat_hand_sel, redraws the
;; fan and the selected card's short status text). Same table-driven dispatch
;; as game/map.s's game_map_update (sys_input_generic_update, own debounce).
;;------------------------------------------------------------------------------
COMBAT_DESC_Y = 165   ;; px, below the card fan (bottom ~151px) — must clear it,
                      ;; the previous COMBAT_DESC_Y=170 cut a black line through
                      ;; the cards (their box goes to y=151/146, desc box was inside)

;;------------------------------------------------------------------------------
;; Public variables
;;------------------------------------------------------------------------------
;; pc_state              — the single player-in-combat struct
;; ec_state[COMBAT_MAX_ENEMIES] — enemy slots; ec_life=0 means the slot is empty
;; combat_enemy_count     — how many of ec_state's slots are in use
;; combat_hand[COMBAT_HAND_MAX] — card catalog indices in hand, CARD_EMPTY = no card
;; combat_hand_count      — how many of combat_hand's slots are in use
;; combat_hand_sel        — index into combat_hand of the currently-raised card

;;------------------------------------------------------------------------------
;; Public routines
;;------------------------------------------------------------------------------
;; game_combat_init
;;   Zeroes pc_state/ec_state and fills in placeholder starting values (see
;;   combat.s — real numbers come from the deck/enemy catalogs once those
;;   exist). Sets combat_enemy_count = 1 with one placeholder enemy. Also
;;   fills combat_hand with a TEMP test hand (5 starter-ish card indices) —
;;   there's no real deck/draw system yet, see TECH.md's array plan.
;;   Modified: AF, BC, DE, HL

;; game_combat_render_hand
;;   Clears nothing — caller clears the screen first. Draws combat_hand as a
;;   fan, combat_hand_sel raised, on top of whatever's already on screen.
;;   Modified: AF, BC, DE, HL

;; game_combat_draw_desc
;;   Erases the status line and redraws it for combat_hand[combat_hand_sel]
;;   (TEMP: gc_card_desc, hardcoded strings — real text comes from the card
;;   catalog once game/cards_data.s exists). Call after any selection change.
;;   Modified: AF, BC, DE, HL

;; game_combat_draw_actors
;;   Draws the placeholder player sprite (frame 0) and the placeholder enemy
;;   sprite (frame = ec_state's enemy_id, slot 0 only). Static art, call once
;;   after any full-screen clear (screen has no other reason to redraw these
;;   yet — no hit animation this increment).
;;   Modified: AF, BC, DE, HL

;; game_combat_hand_update
;;   Per-frame dispatcher for the hand-test view: Left/Right cycle
;;   combat_hand_sel, Space plays the selected card, Return ends the turn
;;   (enemy attacks back). Redraws the hand + status line + HUD on any
;;   change. Debounced the same way game_map_update is (own lock,
;;   sys_input_generic_update has none). No-ops once combat_over is set.
;;   Modified: AF, BC, DE, HL, IX, IY

;; game_combat_end_turn
;;   Runs the enemy's current turn-pattern step (gc_run_enemy_turn — TEMP:
;;   two hardcoded enemies/patterns, see combat.s, real enemy catalog not
;;   built yet) against the player, resets energy to max and both sides'
;;   block to 0, discards the rest of the hand, draws a fresh
;;   COMBAT_DRAW_SIZE hand, then checks for defeat.
;;   Modified: AF, BC, DE, HL, IX, IY

;; game_combat_draw_intention
;;   Shows what ec_state's NEXT pattern step will do (ATACA:n / BLOQUEA:n)
;;   above the enemy sprite, so the player can see the incoming move during
;;   their own turn (StS-style intention icon, text-only for now). Call
;;   after anything that changes ec_state's turn_index.
;;   Modified: AF, BC, DE, HL

;; game_combat_draw_endturn_hint
;;   Static "ENTER: END TURN" text, call once when combat starts — never
;;   redrawn afterward, nothing ever overlaps that row.
;;   Modified: AF, BC, DE, HL

;; game_combat_draw_piles
;;   Tiny draw/discard pile counters (small-digit font) at COMBAT_PILES_Y —
;;   just numbers for now, no icons yet (see the HUD-rework note above).
;;   Modified: AF, BC, DE, HL

;;------------------------------------------------------------------------------
;; TEMP turn-loop slice (one enemy, one target, no discard pile / end-turn /
;; enemy AI yet — see combat.s for what's still missing). Space plays the
;; selected card if pc_state's energy covers gc_card_cost[card_id]: subtracts
;; the cost, runs gc_card_bytecode[card_id] via sys_bytecode_run(IX=pc_state,
;; IY=ec_state — enemy slot 0 only), removes the card from combat_hand, and
;; redraws. Costs/bytecode are hardcoded here to match the test hand's 10
;; cards (design/cards.md) until game/cards_data.s exists.
;;------------------------------------------------------------------------------
;; Two rows, each split left (player, under its sprite) / right (enemy, under
;; its sprite) — matches DeckHero's "stats under the character" placement,
;; step 1 of the HUD rework (still plain text; step 2 swaps in small-digit
;; sprites once a real draw/discard/exhaust pile exists to justify the asset).
COMBAT_HUD_Y  = 86   ;; px, HP row — just under the actor sprites (bottom=85)
COMBAT_HUD2_Y = 95   ;; px, BLK row

;; TEMP ROLLBACK (V.069): game_combat_draw_hud/game_combat_draw_intention are
;; back to plain text — see combat.s for the full story (any card play, even
;; plain damage-only Slash, reset the emulator from V.065 through V.068;
;; bisecting the map-integration changes didn't fix it, so gc_draw_status_icon
;; is suspect — it's now unused/dead code, not deleted, pending diagnosis).
;; TEMP DISABLED (V.065+): the conditional STR/DEX/WEAK/VULN/POISON badges in
;; game_combat_draw_hud are force-skipped — playing Charge (Arremetida, the
;; only starter/common card that applies OP_APPLY_STATUS to the enemy, i.e.
;; the very first live exercise of that opcode AND of a nonzero conditional
;; badge past LIFE/SHIELD) reset the emulator. Exhaustively re-read
;; gc_draw_status_icon, gc_draw_small_digit_at, gc_erase_row,
;; sys_text_draw_small_char_number, sys_render_drawSpriteMaskedAlignedColorizeM0_asm,
;; and sbs_status_target (sys/bytecode.s) for a stack/register bug and found
;; none on paper — root cause NOT identified yet, just isolated by disabling.
;; Re-enable (remove the "jr gchud_no_*" force-skips) once diagnosed; check
;; whether the crash follows the RENDERING (icon draw) or the STATUS EFFECT
;; itself (sbs_status_target) — e.g. by having a test card apply the status
;; without it ever being drawn, or vice versa.

;;------------------------------------------------------------------------------
;; Placeholder actor art (user-authored assets/player.png, assets/enemies.png —
;; 32x40, 2 frames of 16x40 each, side by side). Static single frame this
;; increment (frame 0) — no idle/attack animation state yet.
;;------------------------------------------------------------------------------
S_ACTOR_WIDTH  = 8    ;; bytes (16px, mode 0)
S_ACTOR_HEIGHT = 40   ;; px
PLAYER_X = 12   ;; bytes (8px closer to centre than the original 8, per user direction)
PLAYER_Y = 45   ;; px, below the HUD lines, above the card fan
ENEMY_X  = 56   ;; bytes (8px closer to centre than the original 60)
ENEMY_Y  = 45   ;; px
