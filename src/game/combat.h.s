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

;; Starting player HP for a fresh run. game/run.s's game_run_init_new seeds
;; pc_state with this so the map HUD reads 50/50 before the first fight;
;; game_combat_init's "never initialised / just died" fallback uses it too.
PC_START_LIFE = 50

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

;; Potion row focus (game/combat.s) — 0 = hand has input focus (existing
;; Left/Right/Space behaviour unchanged), 1 = potion row has focus.
;; Toggled by Key_P.
COMBAT_POTION_FOCUS_HAND    = 0
COMBAT_POTION_FOCUS_POTIONS = 1

;;------------------------------------------------------------------------------
;; Hand rendering (fan layout, per user direction — same trick as DeckHero:
;; draw left-to-right so each card's left edge covers the previous card's
;; right edge; the selected card is drawn last, on top, raised a few pixels).
;;------------------------------------------------------------------------------
S_CARDS_WIDTH  = 8    ;; bytes (16px, mode 0)
S_CARDS_HEIGHT = 42   ;; px — 1px shadow line added at the bottom of the art

;;------------------------------------------------------------------------------
;; Real deck/draw/discard/exhaust piles. combat_deck is populated at the
;; start of every fight from game/run.s's run_deck (the player's actual
;; persistent deck, survives between fights) via game_run_copy_deck_to_
;; combat — no longer a hardcoded test deck. 5-card hand. Total cards
;; across deck+hand+discard+exhaust never exceeds run_deck_count, so
;; COMBAT_DECK_MAX just needs to match RUN_DECK_MAX (game/run.h.s) —
;; nothing is created or destroyed, only moved between piles.
;;------------------------------------------------------------------------------
COMBAT_DECK_MAX  = 30
COMBAT_DRAW_SIZE = 5
COMBAT_PILES_Y = 181   ;; px, tiny draw/discard/exhaust-pile counters below the desc line.
                       ;; Was 176, then 180 (+4px); now +1px more per user direction.
COMBAT_INTENT_Y = 35   ;; px, enemy's upcoming pattern step, just above its sprite
COMBAT_ARROW_Y  = 18   ;; px, target-selection arrow (17px tall) — just above
                        ;; COMBAT_INTENT_Y, two-enemy encounters only

COMBAT_HAND_MAX     = 10
COMBAT_HAND_X       = 9    ;; bytes, left edge of leftmost card (centers 10-card fan on 80-byte screen)
COMBAT_HAND_Y        = 118  ;; px, top edge of an unselected card. Was 110,
                             ;; then 120 (+10px), then 119 (-1px); now -1px
                             ;; more per user direction.
COMBAT_HAND_SPACING = 6    ;; bytes between consecutive card starts (< width = overlap)
COMBAT_HAND_RAISE   = 5    ;; px the selected card is drawn higher than the rest
CARD_EMPTY = 0xff

;;------------------------------------------------------------------------------
;; Hand navigation + status line (Left/Right cycles combat_hand_sel, redraws the
;; fan and the selected card's short status text). Same table-driven dispatch
;; as game/map.s's game_map_update (sys_input_generic_update, own debounce).
;;------------------------------------------------------------------------------
COMBAT_DESC_Y = 170   ;; px, below the card fan (bottom ~161px now COMBAT_
                      ;; HAND_Y moved +10px) — must clear it, an earlier
                      ;; COMBAT_DESC_Y=170 (coincidentally the same value,
                      ;; back when the fan sat 10px higher) cut a black
                      ;; line through the cards. Was 165, then 169 (+4px),
                      ;; now +1px more per user direction.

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
;;   Draws the placeholder player sprite (frame 0) and each live enemy's
;;   sprite from its gc_enemy_gfx slot (filled by gci_init_enemy_slot at
;;   fight start). Called after any full-screen clear and on flash/un-flash.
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
;;   Shows what each alive enemy's NEXT pattern step will do (attack/block
;;   icon + value) above its sprite, so the player can plan during their own
;;   turn. Single-enemy mode draws just ENEMY_X; pair mode draws both slot 0
;;   (ENEMY_PAIR_X0) and slot 1 (ENEMY_PAIR_X1) via the shared IX-relative
;;   helper gc_draw_one_intention, skipping any dead slot. Call after
;;   anything that changes an ec_state slot's turn_index.
;;   Modified: AF, BC, DE, HL, IX

;; game_combat_draw_target_arrow
;;   Draws _s_arrow under whichever enemy slot combat_target_sel points at
;;   (COMBAT_ARROW_Y / ENEMY_PAIR_X0 or X1), erasing both possible positions
;;   first. Only actually shown while combat_targeting=1 (aim mode); erases
;;   and stays hidden otherwise. Called after every state change that could
;;   affect it: entering/leaving aim mode, moving the arrow, combat entry
;;   (app.s), and after a card resolves.
;;   Modified: AF, BC, DE, HL

;; game_combat_cancel_targeting
;;   Esc handler (gc_hand_key_actions): leaves aim mode without playing the
;;   card — no energy spent, card stays in hand — hides the arrow, returns
;;   to normal Left/Right hand nav. No-op if not currently aiming.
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
;; Single row (icon-over-number badges, gc_draw_status_icon) per side, split
;; left (player, under its sprite) / right (enemy, under its sprite) —
;; matches DeckHero's "stats under the character" placement.
COMBAT_HUD_Y  = 86   ;; px, badge row — just under the actor sprites (bottom=85)

;; RESOLVED (V.071): the crash-on-any-card-play bug (V.065-V.070) was
;; sys_render_drawSpriteMaskedAlignedColorizeM0_asm (sys/render.s) clobbering
;; IY without restoring it — IY is sys_input_generic_update's live key-table
;; walk pointer while a handler (e.g. playing a card) runs, so drawing any
;; small-digit icon badge mid-dispatch corrupted it, and the dispatcher
;; jumped to garbage on return. Fixed by saving/restoring IY around that call
;; in sys_text_draw_small_char_number (sys/text.s), same as it already did
;; for IX. Root-caused by rolling the HUD back to plain text (proven stable)
;; and re-adding icon badges one at a time until the crash reappeared with
;; just LIFE+SHIELD — see git history for the whole bisection.

;;------------------------------------------------------------------------------
;; Placeholder actor art (user-authored assets/player.png, assets/enemies.png —
;; 32x40, 2 frames of 16x40 each, side by side). Static single frame this
;; increment (frame 0) — no idle/attack animation state yet.
;;------------------------------------------------------------------------------
S_ACTOR_WIDTH  = 8    ;; bytes (16px, mode 0)
S_ACTOR_HEIGHT = 40   ;; px

;; Enemy sprites (assets/sprites/enemies.bin, 25 frames x 320 B) are seeded
;; whole into extra-RAM bank 1 at boot (sl_payload_table, src/sys/loader.s).
;; combat.s's gc_enemy_gfx holds only the frames for the enemies currently
;; on screen (one 320-byte slot per ec_state slot), copied in by
;; gci_init_enemy_slot -> gc_unpack_enemy (a plain bank copy, no
;; decompression). gc_draw_enemy_sprite takes a SLOT index, not an enemy id.
ENEMIES_BANK     = 1        ;; extra RAM bank enemies.bin is seeded into
ENEMIES_BANK_OFF = 0x0000   ;; in-bank offset -> banking window 0x4000
S_ENEMY_FRAME_BYTES = S_ACTOR_WIDTH*S_ACTOR_HEIGHT   ;; 320

;; Combat HUD status-badge icons (assets/sprites/small_icons.bin, 14 frames
;; x S_SMALL_ICONS_WIDTH*S_SMALL_ICONS_HEIGHT B) are seeded whole into
;; extra-RAM bank 0 at boot (sl_payload_table, src/sys/loader.s), after
;; PLAYER's 640 B. gc_draw_status_icon and the intention-icon draw both copy
;; the selected frame out into the resident _icons_buf before blitting it.
ICONS_BANK     = 0          ;; extra RAM bank small_icons.bin is seeded into
ICONS_BANK_OFF = 0x2C00     ;; in-bank offset -> banking window 0x6C00
;; S_SMALL_ICONS_WIDTH(4) * S_SMALL_ICONS_HEIGHT(10) — those constants live
;; in config.h.s, included (via globals.inc) only AFTER this header in
;; combat.s's include order, so this can't be a derived expression here
;; (same cross-header ordering issue as ui.h.s's S_PLAYER_FRAME_BYTES).
S_SMALL_ICONS_FRAME_BYTES = 40

;; Combat/generic/band screen backgrounds all share ONE tileset (assets/
;; maps/combat-tileset.png, 15 tiles x 32 B = 480 B), seeded whole into
;; extra-RAM bank 0 at boot (sl_payload_table, src/sys/loader.s), after
;; ICONS' 560 B. Unlike the other bank families, this one is copied to its
;; resident buffer (_COMBAT_TILESET_BUF) ONCE at boot (game_app_init), not
;; per-draw — the buffer needs a stable, permanent resident home, not
;; per-frame staging, since cpct_etm_setDrawTilemap4x8_ag_asm bakes its
;; address into self-modifying code. That "set" call is otherwise cheap
;; (self-modifying immediate operands, no real per-call cost) and MUST be
;; redone before every draw whose width/height differs from the last draw's
;; — gc_set_tilemap_20x25 (combat.tmx/generic.tmx, both 20x25) vs
;; gc_set_tilemap_band (band.tmx, 20x1) configure different view
;; dimensions against the same tileset pointer; whichever ran last is what
;; the next drawTilemap4x8_ag_asm call uses, so never assume the boot-time
;; config is still active.
COMBAT_BANK     = 0         ;; extra RAM bank combat-tileset.bin is seeded into
COMBAT_BANK_OFF = 0x2E30    ;; in-bank offset -> banking window 0x6E30
COMBAT_TILESET_BYTES = 480  ;; 15 tiles x 32 B (4x8-byte 4x8_ag format)
COMBAT_MAP_WIDTH  = 20      ;; tiles (assets/maps/combat.tmx, generic.tmx)
COMBAT_MAP_HEIGHT = 25      ;; tiles — 20x25x8px = 160x200px = full mode-0 screen
BAND_MAP_WIDTH  = 20        ;; tiles (assets/maps/band.tmx) — full screen width
BAND_MAP_HEIGHT = 1         ;; tiles — one 8px-tall row
BAND_X = 0                  ;; px — game/ui.s's game_draw_band_background,
BAND_Y = 176                ;; px   shared by every screen that draws it
PLAYER_X = 12   ;; bytes (8px closer to centre than the original 8, per user direction)
PLAYER_Y = 45   ;; px, below the HUD lines, above the card fan
ENEMY_X  = 56   ;; bytes (8px closer to centre than the original 60) —
                 ;; single-enemy position (NODE_ELITE/NODE_BOSS fights)
ENEMY_Y  = 45   ;; px

;; Two-enemy ("pair") encounters, per user direction — NODE_COMBAT always
;; spawns both level-1 normals together (Esbirro Oxidado + Limo Acido, ids
;; 0/1) instead of picking one at random. combat_enemy_count (2) selects
;; this layout instead of the single centred ENEMY_X position. HUD badges
;; are LIFE+SHIELD per enemy here (no room for VULN/POISON/other status too)
;; — known v1 limitation. Both enemies' intentions show (game_combat_draw_
;; intention).
;; Playing a single-target attack card (Space) with two enemies alive enters
;; AIM MODE instead of resolving immediately: combat_targeting=1, the arrow
;; shows, Left/Right flip combat_target_sel between the two slots (hand nav
;; is suspended), Space confirms (spends energy, resolves the card against
;; the picked slot), Esc cancels back to normal hand nav (no cost, card
;; stays in hand). See game_combat_play_selected / game_combat_draw_target_
;; arrow / game_combat_cancel_targeting just above.
ENEMY_PAIR_X0 = 44   ;; bytes, left enemy
ENEMY_PAIR_X1 = 62   ;; bytes, right enemy — was 64, -2 bytes (4px) left per
                      ;; user direction (sprite, intention icon, status
                      ;; effects all read this same constant, see combat.s)
