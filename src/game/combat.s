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
.include "game/enemies_data.h.s" ;; ENEMY_L1_* ranges, for enemy selection below
.include "game/cards_data.h.s"   ;; CARD_UPGRADED_BIT/CARD_ID_MASK/CARD_OVERLAY_FRAME, for gc_draw_card
.include "game/potions_data.h.s"   ;; POTION_EMPTY/POTION_INVENTORY_MAX/gc_potion_bytecode
.include "sys/messages.h.s"      ;; MSG_Y/MSG_H, for the victory/defeat hint line
.include "game/ui.h.s"           ;; PLAYER_BANK / PLAYER_BANK_OFF / S_PLAYER_FRAME_BYTES
.include "game/debug.h.s"        ;; DEBUG_ENABLED, for game_debug_force_enemy
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

ec_state::             .ds sizeof_ec * COMBAT_MAX_ENEMIES
combat_enemy_count::   .db 0

combat_hand::         .ds COMBAT_HAND_MAX
combat_hand_count::    .db 0
combat_hand_sel::       .db 0

combat_potion_focus:: .db 0   ;; COMBAT_POTION_FOCUS_HAND at combat start
combat_potion_sel::    .db 0   ;; 0-2, which potion slot is highlighted
combat_pending_potion_slot:: .db 0xFF   ;; 0xFF = no potion mid-targeting;
                                          ;; else 0-2, the run_potions slot
                                          ;; game_combat_play_selected's
                                          ;; confirm-Space should apply
gc_potion_slot_scratch: .db 0
gc_potion_id_scratch:   .db 0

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
gc_cost_digit:  .db 0
gc_cost_upgraded: .db 0            ;; non-zero if the drawn card carries CARD_UPGRADED_BIT
gc_hand_input_locked: .db 0

;; Card catalog (gc_card_desc/gc_card_cost/gc_card_bytecode/gc_card_desc_
;; num_offset) now lives in game/cards_data.s — see design/cards.md for the
;; approved 25-card pool + 8-card starter this data implements.

;; HUD text pieces + scratch — see combat.h.s for the row/column layout
gc_hud_sen:  .asciz "NRG:"
gc_hud_s3:   .asciz "/"
gc_hud_buf: .ds 20

gc_piles_s_deck: .asciz "DECK:"
gc_piles_s_disc: .asciz "DSC:"
gc_piles_s_exh:  .asciz "EXH:"
gc_play_id:   .db 0
gc_play_cost: .db 0
gc_intent_val:  .db 0
gc_intent_x:      .db 0
gc_intent_status_type: .db 0
gc_saved_life:     .db 0
gc_saved_max_life: .db 0
gc_desc_card_id:   .db 0
gci_pick_a:        .db 0
gci_pick_b:         .db 0
gc_steal_amount:    .db 0
gc_aoe_bytecode:   .dw 0
gc_hit_is_atk:     .db 0
gc_anim_state:     .db 0    ;; 0=idle, 1=blink-off wait, 2=number rising
gc_anim_tick0:     .db 0    ;; nInterrupt baseline for the current phase
gc_anim_x:         .db 0
gc_anim_y:         .db 0
gc_anim_value:     .db 0
gc_anim_frames:    .db 0
gc_hud_cursor_x:   .db 0
gc_hud_badge_count: .db 0  ;; player HUD: this call's active-badge count
gc_hud_pstat_count: .db 0  ;; player HUD: last call's active-badge count —
                            ;; floor for the erase width so a badge that
                            ;; just expired doesn't linger forever
                            ;; (nothing would ever erase that far right
                            ;; again once the count shrinks)
gc_hud_estat_count: .db 0  ;; single-enemy HUD: same idea as gc_hud_pstat_
                            ;; count, but for the one active enemy slot in
                            ;; a single-enemy fight. Also the erase width
                            ;; gc_erase_dead_enemies reuses when that enemy
                            ;; dies (whatever this last held IS what's on
                            ;; screen for it).
gc_intent_new_w: .db 0     ;; this call's intention erase width, before
                            ;; flooring against the slot's own last width
gc_hud_intent_w0: .db 0    ;; per-slot floor for gc_draw_one_intention's
gc_hud_intent_w1: .db 0    ;; erase width (slot0 also covers single-enemy
                            ;; mode, which always uses IX=ec_state)
gptb_has_badge:  .db 0     ;; gc_draw_pair_third_badge: 1 if the priority
                            ;; walk found an active status, else 0
gptb_value:      .db 0     ;; ditto: the winning status's value
gptb_new_w:      .db 0     ;; ditto: this call's width before flooring
gc_hud_ethird_w0: .db 0    ;; per-slot floor for the pair-mode third badge
gc_hud_ethird_w1: .db 0    ;; (0 = nothing was showing there last time)
gc_eff_color:      .db 0
gc_eff_base:       .db 0
gc_stat_icon:    .db 0
gc_stat_val:      .db 0
gc_stat_x:         .db 0
gc_stat_y:          .db 0
gc_stat_num_y:       .db 0
gc_stat_tens:         .db 0
gc_stat_units:         .db 0
gc_stat_digit:          .db 0
gc_erase_slot_x:  .db 0
combat_over::  .db 0
combat_abandon:: .db 0   ;; 1 = player picked "abandon combat" (Esc->Y).
;; game/app.s's gau_combat sees it and runs the same gau_defeat path as a
;; real defeat — back to the main menu (game/menu.s), not the map.
;; Cleared by game_combat_init. Kept a plain signal (not a
;; jp game_map_init from here) so game/combat.s never calls into map.
combat_target_sel:: .db 0   ;; 0/1 — which ec_state slot a single-target card
                             ;; hits, only meaningful when combat_enemy_count=2
combat_targeting:: .db 0    ;; 0=normal hand nav, 1=targeting mode: Space on
                             ;; the selected card entered aim mode (arrow
                             ;; shown), Left/Right now move the arrow instead
                             ;; of the hand, Space confirms the attack, Esc
                             ;; cancels back to hand nav without playing
combat_encounter_type:: .db 0   ;; NODE_COMBAT/NODE_ELITE/NODE_BOSS — set by
                                 ;; game/app.s before calling game_combat_init

;; Enemy catalog (gc_enemy_life/gc_enemy_pattern_len/gc_enemy_pattern_table)
;; now lives in game/enemies_data.s — Level 1's real 8-enemy roster from
;; design/enemies.md. Levels 2/3 aren't wired in yet (no level-progression
;; system — run_level always reads 1).

;; TEMP: no return-to-map wiring yet (map->combat transition is still a
;; placeholder, see CLAUDE.md's "what's not built") — combat just freezes
;; here once won/lost.
gc_over_s_victory: .asciz "PLAYER WINS"
gc_over_s_defeat:  .asciz "ENEMY WINS"
gc_over_s_hint:    .asciz "PRESS ANY KEY TO CONTINUE"
gc_over_title_ptr:      .dw 0
gc_over_fill_pattern:   .db 0
gc_over_border_pattern: .db 0
gc_turn_s_player::  .asciz "PLAYER TURN"
gc_turn_s_enemy:   .asciz "ENEMY TURN"
gc_turn_s_end:     .asciz "END OF TURN"

;; Enemy sprite frames — one S_ACTOR_WIDTH*S_ACTOR_HEIGHT (320-byte) slot
;; per ec_state slot, filled by gci_init_enemy_slot -> gc_unpack_enemy with
;; a plain copy out of extra-RAM ENEMIES_BANK. gc_draw_enemy_sprite blits
;; slot N from gc_enemy_gfx + N*320. Only the 2-3 enemies on screen are ever
;; resident.
;;
;; Plain REL area pinned at 0xB120 by -Wl-b_ENEMY_BUF (cfg/build_config.mk),
;; immediately above the shared _scratch_buf (0xAC00, 1312B). Above the
;; AMSDOS load image so not loaded — gci_init_enemy_slot fills it before
;; game_combat_draw_actors reads it. Disjoint from _scratch_buf, so a
;; combat turn banner's background capture (which uses _scratch_buf's
;; first 1024B) leaves these frames intact.
.area _ENEMY_BUF
gc_enemy_gfx: .ds COMBAT_MAX_ENEMIES * S_ACTOR_WIDTH * S_ACTOR_HEIGHT

;; _player_buf -- resident 320-byte staging buffer for the player sprite
;; (player.png frame 0), copied out of extra-RAM PLAYER_BANK by
;; game_combat_draw_actors. Own area so build_config.mk can pin it with
;; -Wl-b_PLAYER_BUF (0xB630).
.area _PLAYER_BUF
_player_buf:: .ds S_PLAYER_FRAME_BYTES

;; _icons_buf -- resident 40-byte staging buffer for one status-badge icon
;; frame (small_icons.bin), copied out of extra-RAM ICONS_BANK by
;; gc_draw_status_icon and the intention-icon draw. Own area so
;; build_config.mk can pin it with -Wl-b_ICONS_BUF (0xB7B8).
.area _ICONS_BUF
_icons_buf:: .ds S_SMALL_ICONS_FRAME_BYTES

;; _combat_tileset_buf -- resident 480-byte home for the combat background's
;; 15-tile flat array (combat-tileset.bin), copied out of extra-RAM
;; COMBAT_BANK ONCE at boot by game_combat_init_background. Unlike the
;; other _*_BUF staging areas, this one is never re-copied per draw:
;; cpct_etm_setDrawTilemap4x8_ag_asm bakes this buffer's address into
;; self-modifying code, so it needs a permanent home, not per-frame
;; staging. Own area so build_config.mk can pin it with
;; -Wl-b_COMBAT_TILESET_BUF (0xB7E0).
.area _COMBAT_TILESET_BUF
_combat_tileset_buf:: .ds COMBAT_TILESET_BYTES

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
;;-----------------------------------------------------------------
;; gc_load_deck_from_run (internal)
;;   Copies run_deck/run_deck_count (game/run.s, resident) into
;;   combat_deck/combat_deck_count. Was game_run_copy_deck_to_combat in
;;   run.s writing INTO combat; inverted so run.s (resident) never pokes
;;   combat.s data and combat.s can page out as an overlay.
;;   Modified: AF, BC, DE, HL
gc_load_deck_from_run:
    ld hl, #run_deck
    ld de, #combat_deck
    ld a, (run_deck_count)
    ld (combat_deck_count), a
    ld b, #0
    ld c, a
    ldir
    ret

;;-----------------------------------------------------------------
;; game_combat_init_background
;;   One-time boot setup: copies the shared 15-tile flat tileset array out
;;   of COMBAT_BANK into the permanent resident buffer _combat_tileset_buf.
;;   Must run before the first draw of any background that uses it
;;   (combat.tmx, generic.tmx, band.tmx) — called from game_app_init, well
;;   before any screen is entered. Never needs to run again: the tileset
;;   bytes themselves never change (only which view dimensions are
;;   configured against them does — see gc_set_tilemap_20x25/
;;   gc_set_tilemap_band, called fresh before every draw).
;;   Input:
;;   Output:
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
game_combat_init_background::
    ld hl, #(0x4000 + COMBAT_BANK_OFF)
    ld de, #_combat_tileset_buf
    ld bc, #COMBAT_TILESET_BYTES
    ld a, #COMBAT_BANK
    jp sys_mem_copy_from_bank

;;-----------------------------------------------------------------
;; gc_set_tilemap_20x25 (public)
;;   Configures easytilemaps for a 20x25-tile view (combat.tmx, generic.tmx
;;   — both this size) against the shared resident tileset. Cheap
;;   (self-modifying immediate operands only) — call before every draw,
;;   never assume a previous call (from this screen or another) left the
;;   right config active; gc_set_tilemap_band uses different dimensions
;;   against the same tileset and may have run since.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
gc_set_tilemap_20x25::
    ld c, #COMBAT_MAP_WIDTH            ;; width in tiles of the view window
    ld b, #COMBAT_MAP_HEIGHT           ;; height in tiles of the view window
    ld de, #COMBAT_MAP_WIDTH           ;; tilemapWidth -- view == whole map,
                                       ;; no scrolling/viewport needed
    ld hl, #_combat_tileset_buf
    jp cpct_etm_setDrawTilemap4x8_ag_asm

;;-----------------------------------------------------------------
;; gc_set_tilemap_band (public)
;;   Same idea as gc_set_tilemap_20x25 but for the 20x1-tile band.tmx (one
;;   8px-tall row spanning the whole screen width) — see game/reward.s.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
gc_set_tilemap_band::
    ld c, #BAND_MAP_WIDTH
    ld b, #BAND_MAP_HEIGHT
    ld de, #BAND_MAP_WIDTH
    ld hl, #_combat_tileset_buf
    jp cpct_etm_setDrawTilemap4x8_ag_asm

;;-----------------------------------------------------------------
;; game_combat_draw_background
;;   Draws the combat screen's background over the whole mode-0 screen
;;   (20x25 tiles x 8x8px = 160x200px). Called instead of
;;   sys_render_clear_front_buffer when entering combat -- the tilemap
;;   already covers every pixel, so there's nothing left to clear.
;;   Requires game_combat_init_background to have run first (boot).
;;   Input:
;;   Output:
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
game_combat_draw_background::
    call gc_set_tilemap_20x25
    ld hl, #0xC000                     ;; screen start, char line 0, 4-byte
                                       ;; aligned -- satisfies drawTilemap's
                                       ;; alignment requirement trivially
    ld de, #_g_combat_tilemap          ;; upper-left tile of the view = the
                                       ;; whole map's first tile (no scroll)
    jp cpct_etm_drawTilemap4x8_ag_asm

game_combat_init::
    xor a
    ld (combat_over), a               ;; was never reset here — a second fight
                                       ;; inherited the first one's "over" flag
                                       ;; and froze immediately (real bug hit
                                       ;; in testing)
    ld (combat_abandon), a            ;; A still 0 here

    ld a, (pc_state+pc_life)          ;; stash life/max_life BEFORE zeroing —
    ld (gc_saved_life), a             ;; HP carries over between fights in
    ld a, (pc_state+pc_max_life)      ;; the same run (StS-style); only reset
    ld (gc_saved_max_life), a         ;; to full below if this is the very
                                       ;; first fight ever (both were still 0,
                                       ;; nothing to carry) or the player just
                                       ;; died (life was 0 — fresh run)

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

    ld a, (gc_saved_max_life)
    or a
    jr z, gci_life_full                ;; never initialized: full life
    ld a, (gc_saved_life)
    or a
    jr z, gci_life_full                ;; player just died: fresh run, full life
    ld a, (gc_saved_life)              ;; otherwise carry over as-is
    ld (pc_state+pc_life), a
    ld a, (gc_saved_max_life)
    ld (pc_state+pc_max_life), a
    jr gci_life_done
gci_life_full:
    ld a, #PC_START_LIFE
    ld (pc_state+pc_life), a
    ld (pc_state+pc_max_life), a
gci_life_done:
    ld a, #3
    ld (pc_state+pc_energy), a
    ld (pc_state+pc_energy_max), a

    xor a
    ld (combat_target_sel), a
    ld (combat_targeting), a
    ld (combat_potion_focus), a
    ld (combat_potion_sel), a
    ld a, #0xFF
    ld (combat_pending_potion_slot), a

    ;; Enemy selection, by combat_encounter_type (set by game/app.s from
    ;; game_map_get_target_type right before this runs), from the Level 1
    ;; roster (game/enemies_data.s): NODE_ELITE picks one of the 2 elites at
    ;; random, NODE_BOSS is the single dedicated boss. NODE_COMBAT (including
    ;; the default 0 at boot, before any node is picked) is a coin flip — per
    ;; user direction, NOT every normal fight should be the two-enemy PAIR
    ;; encounter, only some of them: 50% single (one of the 5 normals,
    ;; random), 50% the pair (two DISTINCT normals, both random).
    ld a, (combat_encounter_type)
    cp #NODE_ELITE
    jr z, gci_elite
    cp #NODE_BOSS
    jr z, gci_boss

    ld a, #1
    call sys_util_get_random_number
    or a
    jr z, gci_normal_single

    ld a, #(ENEMY_L1_NORMAL_COUNT-1)
    call sys_util_get_random_number
    add a, #ENEMY_L1_NORMAL_FIRST
    ld (gci_pick_a), a
gci_pick_b_retry:
    ld a, #(ENEMY_L1_NORMAL_COUNT-1)
    call sys_util_get_random_number
    add a, #ENEMY_L1_NORMAL_FIRST
    ld b, a
    ld a, (gci_pick_a)
    cp b
    jr z, gci_pick_b_retry           ;; must differ from slot 0's pick
    ld a, b
    ld (gci_pick_b), a

    ld a, #2
    ld (combat_enemy_count), a
    ld a, (gci_pick_a)
    ld ix, #ec_state
    ld c, #0
    call gci_init_enemy_slot
    ld a, (gci_pick_b)
    ld ix, #(ec_state+sizeof_ec)
    ld c, #1
    call gci_init_enemy_slot
    jr gci_enemy_done

gci_normal_single:
    ld a, #1
    ld (combat_enemy_count), a
    ld a, #(ENEMY_L1_NORMAL_COUNT-1)
    call sys_util_get_random_number
    add a, #ENEMY_L1_NORMAL_FIRST
    ld ix, #ec_state
    ld c, #0
    call gci_init_enemy_slot
    jr gci_enemy_done

gci_elite:
    ld a, #1
    ld (combat_enemy_count), a
    ld a, #(ENEMY_L1_ELITE_COUNT-1)
    call sys_util_get_random_number
    add a, #ENEMY_L1_ELITE_FIRST
    ld ix, #ec_state
    ld c, #0
    call gci_init_enemy_slot
    jr gci_enemy_done

gci_boss:
    ld a, #1
    ld (combat_enemy_count), a
    ld a, #ENEMY_L1_BOSS
    ld ix, #ec_state
    ld c, #0
    call gci_init_enemy_slot
gci_enemy_done:
    ;; enemy sprites are unpacked per slot by gci_init_enemy_slot above.

    call gc_load_deck_from_run         ;; copy run_deck -> combat_deck
    xor a
    ld (combat_discard_count), a
    ld (combat_exhaust_count), a
    ld (combat_hand_count), a
    ld (combat_hand_sel), a

    call gc_shuffle_deck
    ld b, #COMBAT_DRAW_SIZE
    jp gc_draw_cards

;;-----------------------------------------------------------------
;; gci_init_enemy_slot (internal)
;;   Sets one ec_state slot's enemy_id, resets its turn_index, looks up its
;;   life/max_life from gc_enemy_life (game/enemies_data.s), and unpacks
;;   its sprite frame into gc_enemy_gfx buffer slot C.
;;   Input: A = enemy id, C = gc_enemy_gfx slot (0..COMBAT_MAX_ENEMIES-1),
;;          IX = ec_state slot base (ec_state or ec_state+sizeof_ec)
;;   Modified: AF, BC, DE, HL
gci_init_enemy_slot:
    ld ec_enemy_id(ix), a
    xor a
    ld ec_turn_index(ix), a
    ld a, ec_enemy_id(ix)
    ld hl, #gc_enemy_life
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld ec_life(ix), a
    ld ec_max_life(ix), a
    ld b, ec_enemy_id(ix)             ;; B = enemy id
    ld a, c                           ;; A = buffer slot
    ;; fall through to gc_unpack_enemy (tail)

;;-----------------------------------------------------------------
;; gc_unpack_enemy (internal)
;;   Copies enemy frame B out of extra-RAM ENEMIES_BANK into gc_enemy_gfx
;;   buffer slot A. Plain bank copy -- enemies.bin ships uncompressed on
;;   disc now (see sys/loader.s sl_payload_table), no decrunch needed.
;;   Input: A = slot (0..COMBAT_MAX_ENEMIES-1), B = enemy id (0-7, Level 1)
;;   Modified: AF, BC, DE, HL
gc_unpack_enemy:
    ;; hl = gc_enemy_gfx + slot*S_ENEMY_FRAME_BYTES (dest slot start)
    ld hl, #gc_enemy_gfx
    ld de, #S_ENEMY_FRAME_BYTES
    or a
    jr z, gue_slot_done
gue_slot_loop:
    add hl, de
    dec a
    jr nz, gue_slot_loop
gue_slot_done:
    ex de, hl                        ;; de = dest = gc_enemy_gfx + slot*320
    push de                          ;; save dest across the source-offset calc

    ;; hl = id * S_ENEMY_FRAME_BYTES (arithmetic supports ids 0..24, the full
    ;; enemies.bin sheet; only ids 0-7 are currently backed by real Level 1
    ;; enemy data -- the rest are placeholder frames, unused until level
    ;; progression exists)
    ld hl, #0
    ld de, #S_ENEMY_FRAME_BYTES
    ld a, b
    or a
    jr z, gue_off_done
gue_off_loop:
    add hl, de
    dec a
    jr nz, gue_off_loop
gue_off_done:
    ld de, #(0x4000 + ENEMIES_BANK_OFF)
    add hl, de                       ;; hl = banking-window addr of this frame

    pop de                           ;; de = dest (restored)
    ld bc, #S_ENEMY_FRAME_BYTES
    ld a, #ENEMIES_BANK
    jp sys_mem_copy_from_bank

;;-----------------------------------------------------------------
;; gc_apply_steal_gold (internal)
;;   Deducts gc_steal_amount from run_gold, clamped at 0 (can't go
;;   negative), then redraws the topbar. Used to be a hand-rolled "just the
;;   GOLD field" redraw (game_combat_draw_topbar's OLD text-buffer
;;   implementation corrupted the whole row if called a second time
;;   mid-fight) — the icon+small-digit-font rewrite draws every field
;;   through the same erase-then-redraw pattern gc_draw_status_icon already
;;   uses safely on every HUD refresh, so a plain full redraw is fine now.
;;   Input: gc_steal_amount
;;   Modified: AF, BC, DE, HL
gc_apply_steal_gold:
    ld a, (gc_steal_amount)
    ld c, a
    ld b, #0
    ld hl, (run_gold)
    or a
    sbc hl, bc
    jr nc, gasg_ok
    ld hl, #0                          ;; can't steal more gold than the player has
gasg_ok:
    ld (run_gold), hl
    jp game_combat_draw_topbar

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
;;   the deck runs out; stops silently if both are empty OR the hand is
;;   already at COMBAT_HAND_MAX (real risk now that OP_DRAW cards can stack
;;   draws mid-turn on top of the starting 5-card hand, unlike the old
;;   fixed single call at turn start).
;;   Modified: AF, BC, DE, HL
gc_draw_cards:
gdc_loop:
    ld a, b
    or a
    ret z
    ld a, (combat_hand_count)
    cp #COMBAT_HAND_MAX
    ret nc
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
    call gc_draw_card

    ;; cost label, top-left corner of the card — DeckHero's small-digit HUD
    ;; font (sys_text_draw_small_char_number). Bright Cyan (pen 12) for
    ;; normal cards, Bright Yellow (pen 8) for upgraded ones, matching
    ;; game_combat_draw_desc's name colouring (per user direction).
    ld a, (gc_card_id)
    and #CARD_UPGRADED_BIT
    ld (gc_cost_upgraded), a        ;; stashed across the getScreenPtr call
                                     ;; below, same reason as gc_desc_upgraded
    ld a, (gc_card_id)
    and #CARD_ID_MASK                ;; strip CARD_UPGRADED_BIT before indexing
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
    ex de, hl                      ;; de = dst -- DO NOT clobber D/E below,
                                     ;; sys_text_draw_small_char_number needs
                                     ;; the video address intact in DE (hit
                                     ;; as a real bug: stashing the digit in
                                     ;; D here silently corrupted the dst
                                     ;; address, so nothing drew)
    ld b, #15                      ;; pen 15 = Bright White (PALETTE0)
    ld a, (gc_cost_upgraded)
    or a
    jr z, gc_cost_color_set
    ld b, #8                       ;; upgraded cards: Bright Yellow (pen 8)
gc_cost_color_set:
    ld a, (gc_cost_digit)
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
    ;; IY protection: gc_draw_desc_effective (tail-called below) uses IY to
    ;; resolve the target enemy (gc_resolve_current_target). This routine
    ;; is called from game_combat_hand_prev/next, which sys_input_generic_
    ;; update reaches via a bare `jp` (not `call`) while mid-dispatch, using
    ;; IY as its own live key-table walk pointer — same root cause as the
    ;; V.065-V.070 crash (see combat.h.s). Clobbering IY here without
    ;; restoring it corrupts that dispatch loop, causing a reset the moment
    ;; a card whose description shows an effective value gets selected.
    push iy

    ;; blank the previous line first (strings vary in length). Height must be
    ;; FONT_HEIGHT (9), not 8 — an 8px erase left the glyphs' bottom row behind
    ;; on every redraw, which accumulated into garbled-looking overlap after a
    ;; few selection changes (user-reported bug).
    ld b, #COMBAT_DESC_Y
    ld c, #4                        ;; matches the text's own x start
                                     ;; (game_combat_draw_desc's gc_draw_
                                     ;; card_desc call, below)
    ld d, #9
    ld e, #58                       ;; longest description string is 29
                                     ;; chars (PRECISE SLASH:...VUL,
                                     ;; game/cards_data.s) * FONT_WIDTH(2) —
                                     ;; was 80 (whole screen row, from x=0)
    call gc_erase_row

    ;; combat_hand[combat_hand_sel] -> card id -> shared split-description
    ;; draw (game/cards_data.s's gc_draw_card_desc — also used by reward.s,
    ;; and meant for the future market screen)
    ld a, (combat_hand_sel)
    ld hl, #combat_hand
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; raw card id (may carry CARD_UPGRADED_BIT)
    ld b, #COMBAT_DESC_Y
    ld c, #4                        ;; x=4 bytes — was 2, +2 bytes (4px) per
                                     ;; user direction
    call gc_draw_card_desc

    call gc_draw_desc_effective
    pop iy
    ret

;;-----------------------------------------------------------------
;; gc_draw_desc_effective (internal)
;;   If the selected card is a single-hit attack (OP_DAMAGE/OP_DAMAGE_
;;   REPEAT) or a block card (OP_BLOCK), and the player's current Fuerza/
;;   Debilidad/Destreza actually change its value, shows the EFFECTIVE
;;   value (small digits, right edge of the desc row) coloured green if
;;   raised, red if lowered — matches the enemy intention's own colouring
;;   (gc_compute_effective_atk/blk). Silent no-op if unchanged (nothing to
;;   flag) or the card isn't attack/block (heal/draw/status cards, etc).
;;   Modified: AF, BC, DE, HL, IX
gc_draw_desc_effective:
    ld a, (combat_hand_sel)
    ld hl, #combat_hand
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                        ;; card id (raw, may carry CARD_UPGRADED_BIT)
    ld (gc_desc_card_id), a
    and #CARD_ID_MASK                 ;; strip the flag before indexing
    add a, a
    ld hl, #gc_card_bytecode
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                         ;; hl = bytecode
    ld a, (hl)                        ;; opcode
    inc hl
    ld b, (hl)                        ;; base value (op,val,... shape, true
                                       ;; for OP_DAMAGE/OP_DAMAGE_REPEAT/
                                       ;; OP_BLOCK alike)
    ld ix, #pc_state
    cp #OP_DAMAGE
    jr z, gcde_atk
    cp #OP_DAMAGE_REPEAT
    jr z, gcde_atk
    cp #OP_BLOCK
    jr z, gcde_blk
    ret                                ;; not attack/block: nothing to show
gcde_atk:
    ld a, b
    call gc_resolve_current_target    ;; iy = the enemy this would actually hit
    call gc_compute_incoming_atk
    jr gcde_check
gcde_blk:
    ld a, b
    call gc_compute_effective_blk
gcde_check:
    ld (gc_intent_val), a             ;; reuse the same scratch as intention
    ld a, (gc_eff_color)
    cp #15
    ret z                              ;; unchanged: nothing to flag

    ;; decompose first, so we know whether the effective number needs one
    ;; or two character-cells overwritten (e.g. base "8" boosted to "10")
    ld a, (gc_intent_val)
    ld (gc_stat_units), a
    xor a
    ld (gc_stat_tens), a
gcde_tens_loop:
    ld a, (gc_stat_units)
    cp #10
    jr c, gcde_tens_done
    sub #10
    ld (gc_stat_units), a
    ld a, (gc_stat_tens)
    inc a
    ld (gc_stat_tens), a
    jr gcde_tens_loop
gcde_tens_done:
    ;; pixel X of the base description's own number — overwrite it in
    ;; place instead of appending a separate badge (COMBAT_DESC_Y row
    ;; starts at x=4 bytes, per user direction — see game_combat_draw_desc)
    ld a, (gc_desc_card_id)
    and #CARD_ID_MASK                 ;; strip CARD_UPGRADED_BIT before indexing
    ld hl, #gc_card_desc_num_offset
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                        ;; char offset
    add a, a                          ;; * 2 (font is 2 bytes/char wide,
    add a, #4                         ;; sys/text.s's FONT_WIDTH) + the
    ld (gc_stat_x), a                 ;; row's own x=4 start (was 2 — stale
                                       ;; after the x=2->4 move, real bug:
                                       ;; the effective-value overlay landed
                                       ;; 4px left of the actual number)
    ld a, #COMBAT_DESC_Y
    ld (gc_stat_num_y), a

    ld b, #COMBAT_DESC_Y
    ld a, (gc_stat_x)
    ld c, a
    ld d, #9                          ;; sys/text.s's FONT_HEIGHT
    ld a, (gc_stat_tens)
    or a
    ld e, #4                          ;; 2 chars (2 bytes each) if two digits
    jr nz, gcde_erase
    ld e, #2                          ;; 1 char if one digit
gcde_erase:
    call gc_erase_row

    ld a, (gc_stat_tens)
    or a
    jr z, gcde_units_only
    ld a, (gc_eff_color)
    ld b, a
    ld a, (gc_stat_tens)
    call gc_draw_big_digit_at
    ld a, (gc_stat_x)
    add a, #2                         ;; FONT_WIDTH — next character cell
    ld (gc_stat_x), a
gcde_units_only:
    ld a, (gc_eff_color)
    ld b, a
    ld a, (gc_stat_units)
    call gc_draw_big_digit_at
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_draw_actors
;;
;;  See combat.h.s.
;;
game_combat_draw_actors::
    cpctm_screenPtr_asm de, 0xC000, PLAYER_X, PLAYER_Y   ;; DE = screen dest

    ;; player frame 0 art lives in extra-RAM PLAYER_BANK — copy it into the
    ;; resident _player_buf first. sys_mem_copy_from_bank clobbers DE, so
    ;; stash the screen dest across the call (cf. gc_draw_card).
    push de
    ld hl, #(0x4000 + PLAYER_BANK_OFF)
    ld de, #_player_buf
    ld bc, #S_PLAYER_FRAME_BYTES
    ld a, #PLAYER_BANK
    call sys_mem_copy_from_bank
    pop de

    ld hl, #_player_buf
    ld c, #S_ACTOR_WIDTH
    ld b, #S_ACTOR_HEIGHT
    call cpct_drawSprite_asm

    ld a, (combat_enemy_count)
    cp #2
    jr z, gcda_pair

    xor a                         ;; slot 0
    ld c, #ENEMY_X
    jp gc_draw_enemy_sprite

gcda_pair:
    ;; skip dead slots — otherwise a redraw here (e.g. gc_flash_actor's
    ;; un-flash after hitting the OTHER enemy) brings a dead enemy's sprite
    ;; back from the grave (user-reported bug)
    ld a, (ec_state+ec_life)
    or a
    jr z, gcda_pair_slot1
    xor a                         ;; slot 0
    ld c, #ENEMY_PAIR_X0
    call gc_draw_enemy_sprite
gcda_pair_slot1:
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    ret z
    ld a, #1                      ;; slot 1
    ld c, #ENEMY_PAIR_X1
    jp gc_draw_enemy_sprite

;;-----------------------------------------------------------------
;; gc_draw_enemy_sprite (internal)
;;   Input: A = gc_enemy_gfx slot (0/1), C = x (bytes)
;;   Modified: AF, BC, DE, HL
gc_draw_enemy_sprite:
    ld (gc_stat_icon), a          ;; reuse scratch — not concurrently used
    ld b, #ENEMY_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm    ;; hl = addr (b=ENEMY_Y, c=x already set)
    ex de, hl                     ;; de = dst
    ld hl, #gc_enemy_gfx          ;; slot buffers, filled by gci_init_enemy_slot
    ld a, (gc_stat_icon)
    ld bc, #(S_ACTOR_WIDTH*S_ACTOR_HEIGHT)
gcdes_loop:
    or a
    jr z, gcdes_done
    add hl, bc
    dec a
    jr gcdes_loop
gcdes_done:
    ld c, #S_ACTOR_WIDTH
    ld b, #S_ACTOR_HEIGHT
    call cpct_drawSprite_asm
    ret

;;-----------------------------------------------------------------
;; gc_erase_dead_enemies (internal)
;;   Blanks out any enemy slot whose life is 0 — actor sprite, HUD badges,
;;   intention icon. Harmless no-op to call repeatedly: erasing an already-
;;   blank area just costs a few wasted cycles. Handles single-enemy fights
;;   too now — a single-enemy fight ends combat immediately on death, but
;;   the corpse's sprite was never actually erased before that, so it was
;;   still on screen behind the PLAYER WINS window (user-reported).
;;   Modified: AF, BC, DE, HL
gc_erase_dead_enemies:
    ld a, (combat_enemy_count)
    cp #2
    jr z, gede_pair

    ld a, (ec_state+ec_life)
    or a
    ret nz                             ;; still alive: nothing to erase
    ld b, #ENEMY_Y
    ld c, #ENEMY_X
    ld d, #S_ACTOR_HEIGHT
    ld e, #S_ACTOR_WIDTH
    call gc_erase_row
    ld b, #COMBAT_HUD_Y
    ld c, #ENEMY_X
    ld d, #(S_SMALL_ICONS_HEIGHT+S_SMALL_NUMBERS_HEIGHT)
    ld a, (gc_hud_estat_count)        ;; whatever game_combat_draw_hud last
                                       ;; actually drew for this enemy —
                                       ;; exactly what's on screen to erase
    ld c, a
    add a, a
    add a, a
    add a, c                          ;; a = count*5
    ld e, a
    ld c, #ENEMY_X
    call gc_erase_row
    ld c, #ENEMY_X
    jp gc_erase_intention_icon

gede_pair:
    ld a, (ec_state+ec_life)
    or a
    jr nz, gede_slot1
    ld c, #ENEMY_PAIR_X0
    call gc_erase_enemy_slot_visuals
gede_slot1:
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    ret nz
    ld c, #ENEMY_PAIR_X1
    jp gc_erase_enemy_slot_visuals

;;-----------------------------------------------------------------
;; gc_erase_enemy_slot_visuals (internal)
;;   Blanks EVERYTHING drawn for one pair-mode enemy slot — actor sprite,
;;   HUD life badge, intention icon — once it's confirmed dead. Input: C =
;;   the slot's X (ENEMY_PAIR_X0/X1). Modified: AF, BC, DE, HL
gc_erase_enemy_slot_visuals:
    ld a, c
    ld (gc_erase_slot_x), a
    ld b, #ENEMY_Y
    ld d, #S_ACTOR_HEIGHT
    ld e, #S_ACTOR_WIDTH
    call gc_erase_row
    ld a, (gc_erase_slot_x)
    ld c, a
    ld b, #COMBAT_HUD_Y
    ld d, #(S_SMALL_ICONS_HEIGHT+S_SMALL_NUMBERS_HEIGHT)
    ld e, #16                         ;; LIFE (0-4) + SHIELD (4-8) + third
                                       ;; status badge (8-16), whichever's active
    call gc_erase_row
    ld a, (gc_erase_slot_x)
    ld c, a
    jp gc_erase_intention_icon

;;-----------------------------------------------------------------
;;
;; game_combat_draw_target_arrow
;;
;;  See combat.h.s. Points down at whichever enemy combat_target_sel picks —
;;  only shown while combat_targeting=1 (aim mode, entered by pressing Space
;;  on a single-target attack card). Hidden otherwise, even mid-nav.
;;  Modified: AF, BC, DE, HL
;;
game_combat_draw_target_arrow::
    ld a, (combat_enemy_count)
    cp #2
    ret nz

    ld b, #COMBAT_ARROW_Y
    ld c, #ENEMY_PAIR_X0
    ld d, #S_ARROW_HEIGHT
    ld e, #25                        ;; blank both arrow slots, whichever had
                                      ;; it: ENEMY_PAIR_X0(44) to ENEMY_PAIR_
                                      ;; X1+S_ARROW_WIDTH(62+7=69) = 25B.
                                      ;; Was 40 -> reached x=84, past the
                                      ;; 80-byte screen edge (real bug,
                                      ;; corrupted the next scanline group —
                                      ;; same class already fixed for the
                                      ;; intention icon erase)
    call gc_erase_row

    ld a, (combat_targeting)
    or a
    ret z                             ;; not aiming right now: stay hidden

    ld a, (combat_target_sel)
    or a
    jr nz, gdta_slot1
    ld a, #ENEMY_PAIR_X0
    jr gdta_draw
gdta_slot1:
    ld a, #ENEMY_PAIR_X1
gdta_draw:
    ld c, a
    ld b, #COMBAT_ARROW_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    call cpct_drawSprite_asm
    ret

;;-----------------------------------------------------------------
;; gc_selected_card_is_single_target (internal)
;;   A = 1 if combat_hand[combat_hand_sel]'s bytecode starts with OP_DAMAGE,
;;   OP_DAMAGE_REPEAT or OP_APPLY_STATUS (single enemy hit), else A = 0
;;   (OP_BLOCK/APPLY_STATUS_SELF/APPLY_STATUS_ALL/DAMAGE_ALL/empty hand —
;;   nothing to aim at).
;;   Modified: AF, BC, DE, HL
gc_selected_card_is_single_target:
    ld a, (combat_hand_count)
    or a
    jr z, gsst_no
    ld a, (combat_hand_sel)
    ld hl, #combat_hand
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                        ;; card id
    and #CARD_ID_MASK                 ;; strip CARD_UPGRADED_BIT before indexing
    add a, a
    ld hl, #gc_card_bytecode
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                         ;; hl = bytecode ptr
    ld a, (hl)
    cp #OP_DAMAGE
    jr z, gsst_yes
    cp #OP_DAMAGE_REPEAT
    jr z, gsst_yes
    cp #OP_APPLY_STATUS         ;; single-enemy status card (Taunt/Expose/
    jr z, gsst_yes              ;; Venomous Touch) — also needs aiming in a
                                 ;; two-enemy fight, or it'd always land on
                                 ;; slot 0 regardless of which one you meant
gsst_no:
    xor a
    ret
gsst_yes:
    ld a, #1
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_toggle_target
;;
;;  See combat.h.s. Flips combat_target_sel to the OTHER enemy slot, only if
;;  it's alive (no point aiming at a corpse) and there are two enemies.
;;  Modified: AF, BC, DE, HL
;;
;;-----------------------------------------------------------------
;; gc_targeting_flip (internal)
;;   Flips combat_target_sel 0<->1, skipping to the other slot only if it's
;;   alive (no-op if that slot is dead). Called from game_combat_hand_prev/
;;   next while combat_targeting=1 — Left/Right move the arrow instead of
;;   the hand selection during aim mode (only two enemies, so either
;;   direction just flips). Redraws the arrow.
;;   Modified: AF, BC, DE, HL
gc_targeting_flip:
    ld a, (combat_target_sel)
    or a
    jr nz, gctt_to0
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    ret z                             ;; slot 1 dead: stay on slot 0
    ld a, #1
    jr gctt_store
gctt_to0:
    ld a, (ec_state+ec_life)
    or a
    ret z                             ;; slot 0 dead: stay on slot 1
    xor a
gctt_store:
    ld (combat_target_sel), a
    call game_combat_draw_target_arrow
    jp game_combat_draw_desc          ;; different enemy may have different
                                       ;; status (vuln/etc) — re-run
                                       ;; gc_draw_desc_effective for it

;;-----------------------------------------------------------------
;; game_combat_cancel_targeting
;;   Esc handler: leaves aim mode without playing the card (no energy spent,
;;   card stays in hand), hides the arrow, returns control to normal
;;   Left/Right hand nav. No-op if not currently aiming.
;;   Modified: AF, BC, DE, HL
game_combat_cancel_targeting::
    ld a, (combat_targeting)
    or a
    ret z
    xor a
    ld (combat_targeting), a
    ld a, #0xFF
    ld (combat_pending_potion_slot), a
    jp game_combat_draw_target_arrow

gc_abandon_s: .asciz "ABANDON COMBAT? Y/N"

;;-----------------------------------------------------------------
;; game_combat_esc_pressed
;;   Key_Esc's real handler (see gc_hand_key_actions). While aiming, Esc
;;   still just cancels targeting (game_combat_cancel_targeting) — same as
;;   before. Otherwise it opens a Y/N confirmation; Y abandons the fight
;;   and returns to the main menu — it just raises combat_abandon and
;;   returns; game/app.s's gau_combat then runs the same gau_defeat path as
;;   a real defeat (combat.s never calls into game/map or game/menu
;;   itself). N just dismisses. Blocks on the Y/N wait (a deliberate modal pause, same as
;;   model01's own quit dialog) but still pumps gc_hit_anim_tick so a
;;   still-rising damage number doesn't freeze — see gc_wait_pumped's
;;   comment for why that matters.
;;   Modified: AF, BC, DE, HL
game_combat_esc_pressed::
    ld a, (combat_targeting)
    or a
    jp nz, game_combat_cancel_targeting

    ld hl, #gc_abandon_s
    call sys_messages_show

gcep_wait:
    call cpct_waitVSYNCStart_asm
    call gc_hit_anim_tick
    ld hl, #Key_Y
    call cpct_isKeyPressed_asm
    or a
    jr nz, gcep_yes
    ld hl, #Key_N
    call cpct_isKeyPressed_asm
    or a
    jr nz, gcep_no
    jr gcep_wait

gcep_no:
    jp sys_messages_close

gcep_yes:
    call sys_messages_close
    ld a, #1
    ld (combat_abandon), a            ;; game/app.s does the menu transition
    ret                                ;; next frame (gau_combat -> gau_
                                       ;; defeat), same as a real defeat —
                                       ;; combat never calls game_menu_start
                                       ;; itself


;;-----------------------------------------------------------------
;; gc_x_for_target (internal)
;;   Input: IY = an enemy slot (ec_state or ec_state+sizeof_ec). Output:
;;   C = that slot's screen X (bytes) — ENEMY_X in single-enemy fights,
;;   ENEMY_PAIR_X0/X1 in two-enemy ones. Modified: AF, DE, HL
gc_x_for_target:
    ld a, (combat_enemy_count)
    cp #2
    jr z, gxft_pair
    ld c, #ENEMY_X
    ret
gxft_pair:
    push iy
    pop hl
    ld de, #(ec_state+sizeof_ec)
    or a
    sbc hl, de
    jr nz, gxft_slot0
    ld c, #ENEMY_PAIR_X1
    ret
gxft_slot0:
    ld c, #ENEMY_PAIR_X0
    ret

;;-----------------------------------------------------------------
;; gc_hit_anim_start (internal) / gc_hit_anim_tick (public)
;;
;;   Non-blocking replacement for the old gc_flash_actor/gc_show_damage_
;;   number pair — those used sys_util_delay, which blocks the WHOLE game
;;   (nothing else can run, including future idle animations) until the
;;   hit-flash + floating number finished, several seconds later. Per user
;;   direction: kick the animation off and RETURN immediately; a small
;;   state machine (gc_anim_state) then advances itself one step per call
;;   to gc_hit_anim_tick, which app.s's game_app_update calls every frame
;;   regardless of what else is happening.
;;
;;   Timing uses nInterrupt (sys/system.s) — a free-running byte incremented
;;   by EVERY raw interrupt (~300Hz on PAL CPC, not the 50Hz vsync rate
;;   sys_util_delay waits on), wraps at 256. Elapsed time is computed as a
;;   plain byte subtraction against a per-phase baseline (gc_anim_tick0),
;;   which stays correct across the wrap as long as the compared interval
;;   is well under 128 — true here (tens of ticks, not hundreds).
;;
;;   States (gc_anim_state): 0 = idle. 1 = blink-off (actor erased, waiting
;;   GC_ANIM_FLASH_TICKS before redrawing it). 2 = number rising (one frame
;;   drawn per GC_ANIM_RISE_TICKS, GC_ANIM_RISE_FRAMES total, 1px/frame).
;;
;;   NOTE for future idle animations: this is deliberately a SINGLE combat-
;;   hit animation slot, not a general queue — only one hit animates at a
;;   time (fine today, cards only ever land one hit at a time even for
;;   Scythe's two sequential sys_bytecode_run calls). An idle-animation
;;   system (continuous, per-character, running alongside this one) needs
;;   its own state+tick pair following this same nInterrupt-baseline
;;   pattern, not a shared one — see "velocidad a los comportamientos".
;;
GC_ANIM_FLASH_TICKS = 10  ;; raw interrupts (~300Hz) actor stays blinked off
GC_ANIM_RISE_TICKS  = 30  ;; raw interrupts between each 1px rise step
GC_ANIM_RISE_FRAMES = 10  ;; total rise steps
GC_ANIM_START_Y_OFFSET = 20  ;; px below the actor's own Y to start from

;;-----------------------------------------------------------------
;; gc_wait_pumped (internal)
;;   Same shape as sys_util_delay (B = vsyncs to wait), but calls
;;   gc_hit_anim_tick once per vsync while waiting. Any OTHER blocking
;;   delay in combat code (e.g. the pause between two enemies' attacks)
;;   must use this instead of sys_util_delay directly — otherwise a hit
;;   animation kicked off just before the wait sits in its blink-off
;;   (erased) state the WHOLE time, since nothing calls gc_hit_anim_tick
;;   until control returns to game_app_update's main loop. User-reported:
;;   "mi personaje desaparece un par de segundos" — this was why.
;;   Modified: AF, BC, DE, HL
gc_wait_pumped:
    push bc
    call cpct_waitVSYNCStart_asm
    call gc_hit_anim_tick
    pop bc
    djnz gc_wait_pumped
    ret

;;-----------------------------------------------------------------
;; gc_show_banner (internal)
;;   "PLAYER TURN"/"ENEMY TURN"/"END OF TURN" turn banners — sys_messages_
;;   show draws it, held for GC_BANNER_HOLD vsyncs (pumped, so a still-
;;   rising hit-damage number keeps animating instead of freezing — see
;;   gc_wait_pumped), then closed (background restored). Unlike the
;;   PLAYER WINS/ENEMY WINS window (gc_check_end), which stays up waiting
;;   for a keypress, these are a brief non-blocking-to-the-player beat.
;;   Input: HL = string. Modified: AF, BC, DE, HL
GC_BANNER_HOLD = 40   ;; vsyncs, ~0.8s
gc_show_banner::
    call sys_messages_show
    ld b, #GC_BANNER_HOLD
    call gc_wait_pumped
    jp sys_messages_close

;;   Input: B = Y, C = the ACTOR's own X (same value gc_x_for_target
;;   returns / PLAYER_X), A = damage. The number rises from just past the
;;   sprite's right edge (C+S_ACTOR_WIDTH) — computed here, callers don't
;;   need to offset it themselves.
gc_hit_anim_start:
    or a
    ret z                              ;; 0 damage: nothing to animate
    ld (gc_anim_value), a
    ld a, b
    add a, #GC_ANIM_START_Y_OFFSET     ;; start lower (near the sprite's
    ld (gc_anim_y), a                  ;; middle/bottom), rise up from there

    push bc
    ld d, #S_ACTOR_HEIGHT               ;; blink OFF now — one-time, not
    ld e, #S_ACTOR_WIDTH                ;; itself animated
    call gc_erase_row
    pop bc

    ld a, c
    add a, #S_ACTOR_WIDTH
    ld (gc_anim_x), a

    ld a, #1
    ld (gc_anim_state), a
    ld a, (nInterrupt)
    ld (gc_anim_tick0), a
    ret

gc_hit_anim_tick::
    ld a, (gc_anim_state)
    or a
    ret z                               ;; idle: cheap early exit

    ld a, (nInterrupt)
    ld hl, #gc_anim_tick0
    sub (hl)
    ld b, a                             ;; b = ticks elapsed this phase

    ld a, (gc_anim_state)
    cp #1
    jr z, ghat_flash_phase
    jr ghat_rise_phase

ghat_flash_phase:
    ld a, b
    cp #GC_ANIM_FLASH_TICKS
    ret c                               ;; not due yet
    call game_combat_draw_actors        ;; blink ON
    ld a, #GC_ANIM_RISE_FRAMES
    ld (gc_anim_frames), a
    ld a, #2
    ld (gc_anim_state), a
    ld a, (nInterrupt)
    ld (gc_anim_tick0), a
    ret

ghat_rise_phase:
    ld a, b
    cp #GC_ANIM_RISE_TICKS
    ret c                               ;; not due yet

    ;; erase wherever the number currently sits — harmless no-op the first
    ;; time this phase runs (flash phase never drew a number there)
    ld a, (gc_anim_x)
    ld c, a
    ld a, (gc_anim_y)
    ld b, a
    ld d, #S_SMALL_NUMBERS_HEIGHT
    ld e, #4
    call gc_erase_row

    ld hl, #gc_anim_frames
    dec (hl)
    jr nz, ghat_next_frame
    xor a
    ld (gc_anim_state), a               ;; done — stays erased
    ret

ghat_next_frame:
    ld a, (gc_anim_y)
    dec a
    ld (gc_anim_y), a
    ld a, (gc_anim_x)
    ld (gc_stat_x), a
    ld a, (gc_anim_y)
    ld (gc_stat_num_y), a

    ld a, (gc_anim_value)
    ld (gc_stat_units), a
    xor a
    ld (gc_stat_tens), a
ghat_tens_loop:
    ld a, (gc_stat_units)
    cp #10
    jr c, ghat_tens_done
    sub #10
    ld (gc_stat_units), a
    ld a, (gc_stat_tens)
    inc a
    ld (gc_stat_tens), a
    jr ghat_tens_loop
ghat_tens_done:
    ld a, (gc_stat_tens)
    or a
    jr z, ghat_units_only
    ld a, (gc_stat_tens)
    ld b, #4                            ;; pen 4 = FW_BRIGHT_RED
    call gc_draw_small_digit_at
    ld a, (gc_stat_x)
    add a, #S_SMALL_NUMBERS_WIDTH
    ld (gc_stat_x), a
ghat_units_only:
    ld a, (gc_stat_units)
    ld b, #4
    call gc_draw_small_digit_at

    ld a, (nInterrupt)
    ld (gc_anim_tick0), a
    ret

;;-----------------------------------------------------------------
;; gc_erase_hand_area (internal)
;;   Blanks just the hand + status-line region (cards overlap in a fan, so a
;;   per-card erase would need clipping; this windowed erase avoids touching
;;   the actors/HUD above it instead of a full-screen clear).
;;   Modified: AF, BC, DE, HL
gc_erase_hand_area:
    ld b, #(COMBAT_HAND_Y-COMBAT_HAND_RAISE)  ;; topmost pixel any card
                                     ;; reaches (the raised selected card)
    ld c, #COMBAT_HAND_X            ;; leftmost card's own left edge
    ld d, #(S_CARDS_HEIGHT+COMBAT_HAND_RAISE)  ;; bottom of an unselected
                                     ;; card (deeper than the raised one) -
                                     ;; top of the raised one = full span.
                                     ;; Desc line (below) self-erases in
                                     ;; game_combat_draw_desc, doesn't need
                                     ;; covering here.
    ld e, #(COMBAT_HAND_SPACING*(COMBAT_HAND_MAX-1)+S_CARDS_WIDTH)  ;; from
                                     ;; the leftmost card's left edge to the
                                     ;; rightmost possible card's (hand can
                                     ;; grow to COMBAT_HAND_MAX via draw
                                     ;; effects) right edge. Was c=0 e=80
                                     ;; (whole screen row).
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
    ld a, (combat_targeting)
    or a
    jp nz, gc_targeting_flip          ;; aiming: move the arrow, not the hand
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
    ld a, (combat_targeting)
    or a
    jp nz, gc_targeting_flip          ;; aiming: move the arrow, not the hand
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
    .dw Key_Esc,         game_combat_esc_pressed ;; aim mode: cancel targeting;
                                                  ;; otherwise: abandon-combat Y/N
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
    ;; finish any still-running hit animation (flash/rising number) before
    ;; possibly showing PLAYER WINS/ENEMY WINS — otherwise the message can
    ;; appear while the killing blow's corpse-erase/flash is still
    ;; resolving in the background (user-reported: wanted the dead enemy
    ;; fully gone before the message, not mid-animation). No-op if nothing
    ;; is animating (gc_anim_state already 0).
gcce_finish_anim:
    ld a, (gc_anim_state)
    or a
    jr z, gcce_anim_done
    call cpct_waitVSYNCStart_asm
    call gc_hit_anim_tick
    jr gcce_finish_anim
gcce_anim_done:
    ;; The flash animation's own finish step (gc_hit_anim_tick's ghat_flash_
    ;; phase) unconditionally calls game_combat_draw_actors to "blink back
    ;; on" once its timer expires — including for an enemy that died from
    ;; THIS exact hit, repainting the corpse gc_erase_dead_enemies (called
    ;; by the caller, before this) already erased. Re-erase here, now that
    ;; the animation has fully drained, so nothing can un-erase it after
    ;; this point (user-reported: dead enemy still visible under PLAYER
    ;; WINS).
    call gc_erase_dead_enemies

    ld a, (ec_state+ec_life)
    or a
    jr nz, gcce_check_pc              ;; slot 0 still alive: not a victory
    ld a, (combat_enemy_count)
    cp #2
    jr c, gcce_victory                ;; single-enemy fight, and it's dead
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    jr z, gcce_victory                ;; both dead
gcce_check_pc:
    ld a, (pc_state+pc_life)
    or a
    jr z, gcce_defeat
    ret
gcce_victory:
    ld a, #1
    ld (combat_over), a
    call sys_sound_start_win_music     ;; keeps playing through the reward
                                        ;; screen too — nothing there stops
                                        ;; or restarts it
    ld hl, #gc_over_s_victory
    ld a, #GC_OVER_PEN_WIN
    jp gc_show_end_banner
gcce_defeat:
    ld a, #1
    ld (combat_over), a
    call sys_sound_start_lose_music    ;; game_menu_start (gau_defeat) switches
                                        ;; to menu music once dismissed
    ld hl, #gc_over_s_defeat
    ld a, #GC_OVER_PEN_LOSE
    jp gc_show_end_banner

;; Fixed geometry, wide enough for "PRESS ANY KEY TO CONTINUE" (26 chars)
;; on its own second line — dedicated to this one banner (not sys_messages_
;; show, still used as-is by the single-line abandon-combat Y/N dialog,
;; game_combat_esc_pressed, which doesn't want a second line or a per-
;; outcome colour).
GC_OVER_BOX_W = 60             ;; 26*2 + 8 padding bytes
GC_OVER_BOX_H = 32
GC_OVER_BOX_X = (80-GC_OVER_BOX_W)/2
GC_OVER_BOX_Y = 80
GC_OVER_PEN_WIN  = 10          ;; PALETTE0 pen 10 = firmware 9 = Green (darker than Bright Green, per user direction)
GC_OVER_PEN_LOSE = 4           ;; PALETTE0 pen 4  = firmware 6  = Bright Red

;;-----------------------------------------------------------------
;; gc_show_end_banner (internal)
;;   Draws a 2-line bordered banner: HL's title, then "PRESS ANY KEY TO
;;   CONTINUE" — both centred — filled in A (a PALETTE0 pen). Left on
;;   screen same as the old sys_messages_show call this replaces: app.s
;;   waits for a key then does a full redraw (map/fresh run), no close.
;;   Input: HL = title string, A = fill pen
;;   Modified: AF, BC, DE, HL
gc_show_end_banner:
    ld (gc_over_title_ptr), hl

    ld h, a
    ld l, a
    call sys_render_pen_solid_byte
    ld a, l
    ld (gc_over_fill_pattern), a

    ld h, #MSG_BORDER_PEN
    ld l, #MSG_BORDER_PEN
    call sys_render_pen_solid_byte
    ld a, l
    ld (gc_over_border_pattern), a

    cpctm_screenPtr_asm de, 0xC000, GC_OVER_BOX_X, GC_OVER_BOX_Y
    ld c, #GC_OVER_BOX_W
    ld b, #(GC_OVER_BOX_H+1)   ;; +1: sys_render_draw_box's own "inc b" puts
                                ;; its border one row past the given height
                                ;; (see sys/messages.s's own comment on this)
    ld a, (gc_over_fill_pattern)
    call cpct_drawSolidBox_asm

    cpctm_screenPtr_asm de, 0xC000, GC_OVER_BOX_X, GC_OVER_BOX_Y
    ld c, #GC_OVER_BOX_W
    ld b, #GC_OVER_BOX_H
    ld a, (gc_over_border_pattern)
    ld l, #0                   ;; border only — fill already done above
    call sys_render_draw_box

    ld hl, (gc_over_title_ptr)
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #(GC_OVER_BOX_Y+6)
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, (gc_over_title_ptr)
    ld c, #0
    call sys_text_draw_string

    ld hl, #gc_over_s_hint
    call sys_text_str_length
    add a, a
    ld b, a
    ld a, #80
    sub b
    srl a
    ld c, a
    ld b, #(GC_OVER_BOX_Y+19)
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #gc_over_s_hint
    ld c, #0
    jp sys_text_draw_string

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
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_P
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (gc_hand_input_locked), a
    ret
gchu_check:
    ld hl, #Key_P
    call cpct_isKeyPressed_asm
    or a
    jr z, gchu_no_toggle
    call game_combat_cancel_targeting  ;; no-op if not aiming; otherwise
                                        ;; clears combat_targeting AND
                                        ;; combat_pending_potion_slot before
                                        ;; the toggle below — without this,
                                        ;; P during an armed potion aim left
                                        ;; a stale pending slot that a later
                                        ;; card Space-confirm would silently
                                        ;; consume instead of playing the
                                        ;; card (whole-branch review finding)
    ld a, (combat_potion_focus)
    xor #1
    ld (combat_potion_focus), a
    ld a, #1
    ld (gc_hand_input_locked), a
    ret
gchu_no_toggle:
    ld a, (combat_potion_focus)
    cp #COMBAT_POTION_FOCUS_POTIONS
    jp z, gc_potion_row_update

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
    jr nz, gchu_lock
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z
gchu_lock:
    ld a, #1
    ld (gc_hand_input_locked), a
    ret

;;-----------------------------------------------------------------
;; gc_potion_is_single_target (internal)
;;   Input: A = potion id. Output: A = 1 if its bytecode's first opcode
;;   needs a target (OP_DAMAGE/OP_DAMAGE_REPEAT/OP_APPLY_STATUS — mirrors
;;   gc_selected_card_is_single_target's own opcode list), 0 otherwise.
;;   Modified: AF, DE, HL
gc_potion_is_single_target:
    add a, a
    ld hl, #gc_potion_bytecode
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld a, (hl)
    cp #OP_DAMAGE
    jr z, gpist_yes
    cp #OP_DAMAGE_REPEAT
    jr z, gpist_yes
    cp #OP_APPLY_STATUS
    jr z, gpist_yes
    xor a
    ret
gpist_yes:
    ld a, #1
    ret

;;-----------------------------------------------------------------
;; gc_potion_row_update (internal)
;;   Left/Right moves combat_potion_sel (clamp, no wrap). Space on a
;;   filled slot either uses the potion immediately (self-only effect) or
;;   enters aim mode (single-target — only Extracto Venenoso today) via
;;   the SAME combat_targeting flag cards use, so game_combat_hand_prev/
;;   next's existing "aiming: move the arrow" branch (gc_targeting_flip)
;;   works unchanged for potions too. combat_pending_potion_slot tells
;;   game_combat_play_selected's Space-confirm to run gc_potion_confirm
;;   instead of the card path.
;;   Modified: AF, BC, DE, HL, IX, IY
gc_potion_row_update:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr z, gpru_right
    ld a, (combat_potion_sel)
    or a
    jp z, gpru_locked
    dec a
    ld (combat_potion_sel), a
    jp gpru_locked
gpru_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jr z, gpru_esc
    ld a, (combat_potion_sel)
    cp #(POTION_INVENTORY_MAX-1)
    jp z, gpru_locked
    inc a
    ld (combat_potion_sel), a
    jp gpru_locked
gpru_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    jr z, gpru_space
    call game_combat_esc_pressed
    jp gpru_locked
gpru_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret z                        ;; nothing pressed this frame: stay unlocked

    ld a, (combat_potion_sel)
    ld (gc_potion_slot_scratch), a
    ld hl, #run_potions
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    cp #POTION_EMPTY
    jp z, gpru_locked             ;; empty slot: consume the press, no-op
                                   ;; (jp: gpru_use_now grew past jr's
                                   ;; ±127-byte range, CLAUDE.md gotcha)

    ld (gc_potion_id_scratch), a
    call gc_potion_is_single_target
    or a
    jr z, gpru_use_now

    ld a, (combat_enemy_count)
    cp #2
    jr nz, gpru_use_now           ;; single enemy: nothing to aim, use directly
    ld a, (ec_state+ec_life)
    or a
    jr z, gpru_use_now
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    jr z, gpru_use_now

    ld a, (gc_potion_slot_scratch)
    ld (combat_pending_potion_slot), a
    ld a, #COMBAT_POTION_FOCUS_HAND
    ld (combat_potion_focus), a
    ld a, #1
    ld (combat_targeting), a
    call game_combat_draw_target_arrow
    jr gpru_locked

gpru_use_now:
    ld ix, #pc_state
    ld a, (gc_potion_id_scratch)
    add a, a
    ld hl, #gc_potion_bytecode
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld iy, #ec_state
    ld a, (combat_enemy_count)
    cp #2
    jr nz, gpru_target_ok
    ld a, (combat_target_sel)
    or a
    jr z, gpru_target_ok
    ld iy, #(ec_state+sizeof_ec)
gpru_target_ok:
    call sys_bytecode_run

    ld a, (gc_potion_slot_scratch)
    call game_run_remove_potion

    ld a, (sys_bytecode_pending_draw)  ;; same OP_DRAW consume as
    or a                                ;; gc_potion_confirm above --
    jr z, gpru_no_draw                  ;; whole-branch review finding
    ld b, a
    call gc_draw_cards
    xor a
    ld (sys_bytecode_pending_draw), a
    call gc_erase_hand_area
    call game_combat_render_hand
gpru_no_draw:

    call game_draw_potion_slots
    call game_combat_draw_hud
    call game_combat_draw_topbar
    call gc_check_end

gpru_locked:
    ld a, #1
    ld (gc_hand_input_locked), a
    ret

;;-----------------------------------------------------------------
;; gc_potion_confirm (internal)
;;   Reached from game_combat_play_selected when a potion (not a card) is
;;   mid-targeting and this Space press confirms it — applies
;;   gc_potion_bytecode[run_potions[combat_pending_potion_slot]] against
;;   the currently-aimed enemy slot (combat_target_sel), same targeting
;;   convention game_combat_play_selected's own card-confirm path uses.
;;   Modified: AF, BC, DE, HL, IX, IY
gc_potion_confirm:
    xor a
    ld (combat_targeting), a
    ld a, (combat_pending_potion_slot)
    ld (gc_potion_slot_scratch), a
    ld hl, #run_potions
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    cp #POTION_EMPTY  ;; defensive: a stale combat_pending_potion_slot
                      ;; (whole-branch review finding) could point at a
                      ;; slot that's since been emptied by something else
                      ;; (e.g. used via the out-of-combat inventory
                      ;; overlay mid-combat is impossible, but a second
                      ;; stale P-toggle race is the class of bug this
                      ;; guards against). Bail out clean instead of
                      ;; indexing gc_potion_bytecode with garbage.
    jr nz, gpc_have_id
    xor a
    ld (combat_targeting), a
    ld a, #0xFF
    ld (combat_pending_potion_slot), a
    jp game_combat_draw_target_arrow  ;; every other exit path redraws
                                       ;; this; the arrow could otherwise
                                       ;; linger on screen for a frame
gpc_have_id:
    ld hl, #gc_potion_bytecode
    add a, a
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld ix, #pc_state
    ld iy, #ec_state
    ld a, (combat_enemy_count)
    cp #2
    jr nz, gpc_target_ok
    ld a, (combat_target_sel)
    or a
    jr z, gpc_target_ok
    ld iy, #(ec_state+sizeof_ec)
gpc_target_ok:
    call sys_bytecode_run

    ld a, #0xFF
    ld (combat_pending_potion_slot), a
    ld a, (gc_potion_slot_scratch)
    call game_run_remove_potion

    ld a, (sys_bytecode_pending_draw)  ;; Aliento de Niebla (OP_DRAW) --
    or a                                ;; same consume-the-counter contract
    jr z, gpc_no_draw                   ;; as the card path (gcps_no_draw),
    ld b, a                             ;; whole-branch review finding: left
    call gc_draw_cards                  ;; unconsumed, the draw silently
    xor a                               ;; never happened and leaked into
    ld (sys_bytecode_pending_draw), a   ;; the next card played instead
    call gc_erase_hand_area
    call game_combat_render_hand
gpc_no_draw:

    call game_draw_potion_slots
    call game_combat_draw_target_arrow
    call gc_erase_dead_enemies
    call game_combat_draw_hud
    call game_combat_draw_topbar
    jp gc_check_end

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
    push de                         ;; save screen dest across the bank copy

    ;; icon art lives in extra-RAM ICONS_BANK — copy the selected frame
    ;; into the resident _icons_buf first. sys_mem_copy_from_bank clobbers
    ;; DE, so the screen dest was stashed above (cf. gc_draw_card).
    ld hl, #0
    ld de, #S_SMALL_ICONS_FRAME_BYTES
    ld a, (gc_stat_icon)
    or a
    jr z, gdsi_off_done
gdsi_off_loop:
    add hl, de
    dec a
    jr nz, gdsi_off_loop
gdsi_off_done:
    ld de, #(0x4000 + ICONS_BANK_OFF)
    add hl, de                      ;; hl = banking-window addr of this frame

    ld de, #_icons_buf
    ld bc, #S_SMALL_ICONS_FRAME_BYTES
    ld a, #ICONS_BANK
    call sys_mem_copy_from_bank

    pop de                          ;; de = screen dest (restored)
    ld hl, #_icons_buf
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
    jr z, gdsi_single_digit

    ld a, (gc_stat_tens)
    ld b, #15                       ;; pen 15 = white — status-icon numbers,
    call gc_draw_small_digit_at     ;; per user direction (card cost stays
                                     ;; Orange, pen 5, see gc_draw_hand_card_y)
    ld a, (gc_stat_x)
    add a, #S_SMALL_NUMBERS_WIDTH
    ld (gc_stat_x), a               ;; units digit goes one digit-width right
    jr gdsi_units_only
gdsi_single_digit:
    ld a, (gc_stat_x)               ;; single digit: shift right by one
    add a, #S_SMALL_NUMBERS_WIDTH   ;; digit-width so it right-aligns with
    ld (gc_stat_x), a               ;; where a 2-digit value's units digit
                                     ;; would land (user-reported: single-
                                     ;; digit values looked left-shifted
                                     ;; next to two-digit ones)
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
;; gc_draw_big_digit_at (internal)
;;   Same as gc_draw_small_digit_at, but at the REGULAR font's size — used
;;   only for overwriting a description's own damage/block number in place
;;   (gc_draw_desc_effective), so it matches the surrounding text instead
;;   of looking like a tiny mismatched badge.
;;   Input: A = digit (0-9), B = colour. Reads (gc_stat_x),(gc_stat_num_y).
;;   Modified: AF, BC, DE, HL
gc_draw_big_digit_at:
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
    call sys_text_draw_big_char_number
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
    ;; Badges are packed contiguously (no reserved gaps for absent status
    ;; icons) — pre-count how many are ACTUALLY active right now (LIFE+
    ;; SHIELD always, STR/DEX/WEAK/VULN only if nonzero) so the erase only
    ;; spans that many badge-slots, not a fixed LIFE+SHIELD+STR+DEX+WEAK+
    ;; VULN worst case. Floored against gc_hud_pstat_count (the count THIS
    ;; SAME routine last drew) — a badge that just expired (count shrank
    ;; since last call) still needs erasing out to where it used to sit,
    ;; or it lingers forever since nothing else ever reaches that far right.
    ld a, #2                          ;; LIFE + SHIELD, always drawn
    ld (gc_hud_badge_count), a
    ld a, (pc_state+pc_status_str)
    or a
    jr z, gchud_pcount_no_str
    ld hl, #gc_hud_badge_count
    inc (hl)
gchud_pcount_no_str:
    ld a, (pc_state+pc_status_dex)
    or a
    jr z, gchud_pcount_no_dex
    ld hl, #gc_hud_badge_count
    inc (hl)
gchud_pcount_no_dex:
    ld a, (pc_state+pc_status_weak)
    or a
    jr z, gchud_pcount_no_weak
    ld hl, #gc_hud_badge_count
    inc (hl)
gchud_pcount_no_weak:
    ld a, (pc_state+pc_status_vuln)
    or a
    jr z, gchud_pcount_no_vuln
    ld hl, #gc_hud_badge_count
    inc (hl)
gchud_pcount_no_vuln:

    ld a, (gc_hud_badge_count)
    ld b, a
    ld a, (gc_hud_pstat_count)
    cp b
    jr nc, gchud_pcount_have_max      ;; prev >= cur: keep prev (in a)
    ld a, b                           ;; cur > prev: use cur
gchud_pcount_have_max:
    ld (gc_hud_pstat_count), a        ;; stash for NEXT call's own floor
    ld c, a
    add a, a
    add a, a
    add a, c                          ;; a = count*5 (icon+number slot width)
    ld e, a

    ld b, #COMBAT_HUD_Y
    ld c, #PLAYER_X
    ld d, #(S_SMALL_ICONS_HEIGHT+S_SMALL_NUMBERS_HEIGHT)
    call gc_erase_row

    ld a, #PLAYER_X
    ld (gc_hud_cursor_x), a

    ld a, (pc_state+pc_life)
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_LIFE
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a

    ld a, (pc_state+pc_block)
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_SHIELD
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a

    ld a, (pc_state+pc_status_str)
    or a
    jr z, gchud_no_pstr
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_FORCE
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a
gchud_no_pstr:

    ld a, (pc_state+pc_status_dex)
    or a
    jr z, gchud_no_pdex
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_DEXTERITY
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a
gchud_no_pdex:

    ld a, (pc_state+pc_status_weak)
    or a
    jr z, gchud_no_pweak
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_WEAK
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a
gchud_no_pweak:

    ld a, (pc_state+pc_status_vuln)   ;; user-reported: boss-inflicted
    or a                               ;; Vulnerable on the PLAYER never
    jr z, gchud_no_pvuln               ;; showed — no slot existed for it
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_VULNERABLE
    call gc_draw_status_icon
gchud_no_pvuln:

    ld a, (combat_enemy_count)
    cp #2
    jp z, gchud_pair

    ld a, #2                          ;; LIFE + SHIELD, always drawn
    ld (gc_hud_badge_count), a
    ld a, (ec_state+ec_status_vuln)
    or a
    jr z, gchud_ecount_no_vuln
    ld hl, #gc_hud_badge_count
    inc (hl)
gchud_ecount_no_vuln:
    ld a, (ec_state+ec_status_poison)
    or a
    jr z, gchud_ecount_no_poison
    ld hl, #gc_hud_badge_count
    inc (hl)
gchud_ecount_no_poison:

    ld a, (gc_hud_badge_count)
    ld b, a
    ld a, (gc_hud_estat_count)
    cp b
    jr nc, gchud_ecount_have_max      ;; prev >= cur: keep prev (in a)
    ld a, b                           ;; cur > prev: use cur
gchud_ecount_have_max:
    ld (gc_hud_estat_count), a        ;; stash for NEXT call's own floor
                                       ;; (and gc_erase_dead_enemies' erase)
    ld c, a
    add a, a
    add a, a
    add a, c                          ;; a = count*5 (icon+number slot width)
    ld e, a

    ld b, #COMBAT_HUD_Y
    ld c, #ENEMY_X
    ld d, #(S_SMALL_ICONS_HEIGHT+S_SMALL_NUMBERS_HEIGHT)
    call gc_erase_row

    ld a, #ENEMY_X
    ld (gc_hud_cursor_x), a

    ld a, (ec_state+ec_life)
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_LIFE
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a

    ld a, (ec_state+ec_block)
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_SHIELD
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a

    ld a, (ec_state+ec_status_vuln)
    or a
    jr z, gchud_no_evuln
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_VULNERABLE
    call gc_draw_status_icon
    ld a, (gc_hud_cursor_x)
    add a, #5
    ld (gc_hud_cursor_x), a
gchud_no_evuln:

    ld a, (ec_state+ec_status_poison)
    or a
    jr z, gchud_no_epoison
    ld d, a
    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, #ICON_POISON
    call gc_draw_status_icon
gchud_no_epoison:
    ret

gchud_pair:
    ;; two-enemy encounter — LIFE + SHIELD + ONE more status badge per
    ;; enemy (whichever is active, see gc_draw_pair_third_badge) — still no
    ;; room for showing several status icons at once (combat.h.s's ENEMY_
    ;; PAIR_X0/X1 note). Dead slots (life==0) are skipped entirely —
    ;; gc_erase_dead_enemies already blanked the badges, redrawing them
    ;; here every hud refresh would undo that. Tighter 4px spacing than
    ;; single-enemy mode's 5px (three badges need to fit, not two).
    ld a, (ec_state+ec_life)
    or a
    jr z, gchud_pair_slot1
    ld d, a
    ld a, #ICON_LIFE
    ld b, #COMBAT_HUD_Y
    ld c, #ENEMY_PAIR_X0
    call gc_draw_status_icon

    ld a, (ec_state+ec_block)
    ld d, a
    ld a, #ICON_SHIELD
    ld b, #COMBAT_HUD_Y
    ld c, #(ENEMY_PAIR_X0+4)
    call gc_draw_status_icon

    ld ix, #ec_state
    ld c, #(ENEMY_PAIR_X0+8)
    call gc_draw_pair_third_badge

gchud_pair_slot1:
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    ret z
    ld d, a
    ld a, #ICON_LIFE
    ld b, #COMBAT_HUD_Y
    ld c, #ENEMY_PAIR_X1
    call gc_draw_status_icon

    ld a, (ec_state+sizeof_ec+ec_block)
    ld d, a
    ld a, #ICON_SHIELD
    ld b, #COMBAT_HUD_Y
    ld c, #(ENEMY_PAIR_X1+4)
    call gc_draw_status_icon

    ld ix, #(ec_state+sizeof_ec)
    ld c, #(ENEMY_PAIR_X1+8)
    call gc_draw_pair_third_badge
    ret

;;-----------------------------------------------------------------
;; gc_draw_pair_third_badge (internal)
;;   Draws whichever status is active on this enemy slot, priority
;;   Vulnerable > Debilidad > Veneno > Fuerza > Destreza (first one found,
;;   only one shown — no room for more in pair mode). Unlike LIFE/SHIELD
;;   (always drawn every refresh), this badge can go from "showing
;;   something" to "showing nothing" (status decayed to 0) between
;;   redraws, so it erases its own footprint first — sized to THIS badge
;;   (0 if none active, icon+1-digit, or icon+2-digit), floored against
;;   this slot's own gc_hud_ethird_w0/w1 (whatever it last actually drew)
;;   so a shrinking/disappearing badge doesn't leave stale pixels behind.
;;   Input: IX = enemy slot, C = x. Modified: AF, BC, DE, HL
gc_draw_pair_third_badge:
    ld a, c
    ld (gc_hud_cursor_x), a           ;; gc_erase_row below clobbers C

    ;; priority walk: find (icon in A, value in D) of the first active
    ;; status, or fall through to gptb_p_none if all four are 0
    ld a, cbt_status_vuln(ix)
    or a
    jr z, gptb_p_weak
    ld d, a
    ld a, #ICON_VULNERABLE
    jr gptb_p_found
gptb_p_weak:
    ld a, cbt_status_weak(ix)
    or a
    jr z, gptb_p_poison
    ld d, a
    ld a, #ICON_WEAK
    jr gptb_p_found
gptb_p_poison:
    ld a, cbt_status_poison(ix)
    or a
    jr z, gptb_p_str
    ld d, a
    ld a, #ICON_POISON
    jr gptb_p_found
gptb_p_str:
    ld a, cbt_status_str(ix)
    or a
    jr z, gptb_p_dex
    ld d, a
    ld a, #ICON_FORCE
    jr gptb_p_found
gptb_p_dex:
    ld a, cbt_status_dex(ix)
    or a
    jr z, gptb_p_none
    ld d, a
    ld a, #ICON_DEXTERITY
gptb_p_found:
    ld (gc_stat_icon), a
    ld a, d
    ld (gptb_value), a
    ld a, #1
    ld (gptb_has_badge), a
    ld a, d
    cp #10
    ld a, #6                          ;; icon (4B) + 1-digit number (2B)
    jr c, gptb_p_width_done
    ld a, #8                          ;; icon (4B) + 2-digit number (4B)
    jr gptb_p_width_done
gptb_p_none:
    xor a
    ld (gptb_has_badge), a
gptb_p_width_done:
    ld (gptb_new_w), a

    push ix
    pop hl
    ld bc, #(ec_state+sizeof_ec)
    or a
    sbc hl, bc
    ld hl, #gc_hud_ethird_w0
    jr nz, gptb_p_slot_done
    ld hl, #gc_hud_ethird_w1
gptb_p_slot_done:
    ld a, (hl)
    ld b, a
    ld a, (gptb_new_w)
    cp b
    jr nc, gptb_p_have_max            ;; new >= stored: keep new (in a)
    ld a, b                           ;; stored > new: use stored
gptb_p_have_max:
    ld e, a                           ;; e = erase width
    ld a, (gptb_new_w)
    ld (hl), a                        ;; stash new width as next call's floor

    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld d, #(S_SMALL_ICONS_HEIGHT+S_SMALL_NUMBERS_HEIGHT)
    call gc_erase_row

    ld a, (gptb_has_badge)
    or a
    ret z                              ;; nothing active: erase only, done

    ld b, #COMBAT_HUD_Y
    ld a, (gc_hud_cursor_x)
    ld c, a
    ld a, (gptb_value)
    ld d, a
    ld a, (gc_stat_icon)
    jp gc_draw_status_icon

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
;;  Plays combat_hand[combat_hand_sel] if pc_state has enough energy. Against
;;  a single enemy, or for a card with nothing to aim (block/status/AOE),
;;  resolves immediately. Against two enemies with a single-target attack
;;  card, the first Space press enters aim mode instead (combat_targeting=1,
;;  arrow shown, no cost yet) — a second Space (gcps_confirm) then spends the
;;  energy and resolves against combat_target_sel. See combat.h.s.
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_combat_play_selected::
    ld a, (combat_pending_potion_slot)
    cp #0xFF
    jp nz, gc_potion_confirm

    ld a, (combat_hand_count)
    or a
    ret z

    ld a, (combat_hand_sel)
    ld hl, #combat_hand
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gc_play_id), a                ;; raw (may carry CARD_UPGRADED_BIT)
    and #CARD_ID_MASK                 ;; strip it before indexing

    ld hl, #gc_card_cost
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gc_play_cost), a

    ld a, (pc_state+pc_energy)
    ld hl, #gc_play_cost
    cp (hl)
    ret c                            ;; not enough energy: no-op (also blocks
                                      ;; confirming an unaffordable card from
                                      ;; aim mode — energy can't have changed
                                      ;; while aiming, but check stays cheap)

    ld a, (combat_targeting)
    or a
    jr nz, gcps_confirm               ;; already aiming: this Space confirms

    call gc_selected_card_is_single_target
    or a
    jr z, gcps_deduct                 ;; not a single-target attack: play now
    ld a, (combat_enemy_count)
    cp #2
    jr nz, gcps_deduct                ;; single-enemy fight: nothing to aim
    ld a, (ec_state+ec_life)
    or a
    jr z, gcps_deduct                 ;; slot 0 already dead: only slot 1
                                       ;; left, nothing to choose — hit it
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    jr z, gcps_deduct                 ;; slot 1 already dead: only slot 0
                                       ;; left, nothing to choose — hit it

    ld a, #1                          ;; enter aim mode instead of playing:
    ld (combat_targeting), a          ;; Left/Right now move the arrow, Space
    jp game_combat_draw_target_arrow  ;; confirms, Esc cancels — no energy
                                       ;; spent, card stays in hand until then

gcps_confirm:
    xor a
    ld (combat_targeting), a

gcps_deduct:
    ld hl, #gc_play_cost
    ld a, (pc_state+pc_energy)
    sub (hl)
    ld (pc_state+pc_energy), a

    ld a, (gc_play_id)
    and #CARD_ID_MASK                ;; strip CARD_UPGRADED_BIT before indexing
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

    ld a, (hl)                       ;; peek at the opcode without consuming
    cp #OP_DAMAGE_ALL                ;; it — sys_bytecode_step needs to see
    jr z, gcps_target_all            ;; it fresh when it actually runs
    cp #OP_APPLY_STATUS_ALL          ;; Venomous Mist/Mass Weaken — same
    jr z, gcps_target_all            ;; per-alive-slot re-run trick as DAMAGE_ALL

    ld iy, #ec_state                 ;; target slot 0 by default — single-
                                      ;; target cards
    ld a, (combat_enemy_count)
    cp #2
    jr nz, gcps_target_ok            ;; single-enemy fight: always slot 0
    ld a, (combat_target_sel)        ;; two-enemy fight: honour the arrow
    or a
    jr z, gcps_target_ok             ;; sel==0: slot 0 (already loaded)
    ld iy, #(ec_state+sizeof_ec)     ;; sel==1: slot 1
gcps_target_ok:
    ld a, ec_life(iy)
    or a
    jr nz, gcps_target_alive
    ld iy, #ec_state                 ;; chosen slot is dead: fall back to
                                      ;; the other one (if it's the one alive)
    ld a, ec_life(iy)
    or a
    jr nz, gcps_target_alive
    ld iy, #(ec_state+sizeof_ec)
gcps_target_alive:
    ld a, (hl)                       ;; peek again: only attack cards get a
    cp #OP_DAMAGE                    ;; hit flash + floating number
    jr z, gcps_p_atk
    cp #OP_DAMAGE_REPEAT
    jr nz, gcps_p_not_atk
gcps_p_atk:
    ld a, #1
    jr gcps_p_flag
gcps_p_not_atk:
    xor a
gcps_p_flag:
    ld (gc_hit_is_atk), a
    call sys_bytecode_run

    ld a, (gc_hit_is_atk)
    or a
    jr z, gcps_p_no_flash
    ld b, #ENEMY_Y
    call gc_x_for_target             ;; iy unchanged by sys_bytecode_run
    ld a, (sys_bytecode_last_damage)
    call gc_hit_anim_start            ;; no-op internally if damage is 0
gcps_p_no_flash:
    jr gcps_ran

gcps_target_all:
    ;; OP_DAMAGE_ALL (Scythe, Power Wave) / OP_APPLY_STATUS_ALL (Venomous
    ;; Mist, Mass Weaken): run the WHOLE card bytecode once per alive enemy
    ;; slot — sys_bytecode_run consumes/advances HL as it interprets, so it
    ;; must be reloaded from the bytecode's start before each run. Fine for
    ;; the current catalog (every ALL-scoped card is just the ALL op plus
    ;; OP_EXHAUST — OP_EXHAUST is idempotent, safe to hit twice on a 2-enemy
    ;; fight); a card mixing an ALL op with a self-effect would double-apply
    ;; the self-effect and need a different approach.
    ld (gc_aoe_bytecode), hl
    ld a, (ec_state+ec_life)
    or a
    jr z, gcps_all_slot1
    ld iy, #ec_state
    call sys_bytecode_run
    ld b, #ENEMY_Y
    call gc_x_for_target
    ld a, (sys_bytecode_last_damage)
    call gc_hit_anim_start            ;; no-op internally if damage is 0
gcps_all_slot1:
    ld a, (combat_enemy_count)
    cp #2
    jr nz, gcps_ran                  ;; single-enemy fight: only one target
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    jr z, gcps_ran
    ld hl, (gc_aoe_bytecode)
    ld iy, #(ec_state+sizeof_ec)
    call sys_bytecode_run
    ld b, #ENEMY_Y
    call gc_x_for_target
    ld a, (sys_bytecode_last_damage)
    call gc_hit_anim_start            ;; no-op internally if damage is 0
gcps_ran:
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

    ld a, (sys_bytecode_pending_draw) ;; OP_DRAW (Brace/Swift Theft/Offering)
    or a                               ;; — sys/bytecode.s only accumulates
    jr z, gcps_no_draw                 ;; this counter, game/combat.s is the
    ld b, a                            ;; one that actually moves cards
    call gc_draw_cards                 ;; (clamped to COMBAT_HAND_MAX itself)
    xor a
    ld (sys_bytecode_pending_draw), a
gcps_no_draw:

    ;; redraw first — the played card visually leaves the hand — THEN check
    ;; for victory/defeat, so the VICTORY/DEFEATED overlay (if any) lands on
    ;; top of the already-updated hand instead of the fight seeming to end
    ;; mid-animation with the just-played card still sitting there
    ;; (user-reported: "queda raro")
    call gc_erase_hand_area
    call game_combat_render_hand
    call game_combat_draw_desc
    call game_combat_draw_piles
    call game_combat_draw_target_arrow    ;; re-evaluates against the NEW
                                           ;; selected card — hides if it's
                                           ;; not a single-target attack
    call gc_erase_dead_enemies
    call game_combat_draw_hud
    call game_combat_draw_topbar      ;; life/gold shown there too now — keep
                                       ;; it in sync with every HUD refresh

    call gc_check_end
    ld a, (combat_over)
    or a
    ret nz                            ;; already won/lost

    ld a, (pc_state+pc_energy)
    or a
    ret nz                            ;; energy left: wait for the player
    jp game_combat_end_turn           ;; out of energy — auto-advance,
                                       ;; per user direction, no need to
                                       ;; press Enter with nothing left to play

;;-----------------------------------------------------------------
;; gc_run_enemy_turn (internal)
;;   Runs each alive enemy's current pattern step against pc_state ONE AT A
;;   TIME (not both at once): after slot 0 acts, redraws the HUD so the
;;   result is visible, then waits ~1s (GC_ENEMY_TURN_DELAY vsyncs) before
;;   slot 1 acts — matters for two-enemy encounters so the player can see
;;   who did what. Stops early (no slot 1, no delay) if the player already
;;   died from slot 0's hit. Advances/wraps each acting enemy's turn_index.
;;   Modified: AF, BC, DE, HL, IX, IY
GC_ENEMY_TURN_DELAY = 50   ;; vsyncs (~1s PAL) between each enemy's action
gc_run_enemy_turn:
    ld a, (ec_state+ec_life)
    or a
    jr z, gret_skip0

    ld ix, #ec_state
    call gc_run_one_enemy_turn
    call gc_erase_intention_slot0     ;; already acted: clear its icon, the
                                       ;; new upcoming move (next turn's) is
                                       ;; only shown again once the player's
                                       ;; next turn starts (game_combat_end_
                                       ;; turn's post-draw redraws all)
    call game_combat_draw_hud         ;; show slot 0's action before pausing
    call game_combat_draw_topbar      ;; keep the topbar's life/gold in sync

    ld a, (pc_state+pc_life)
    or a
    ret z                              ;; player just died: stop, no slot 1

    ld a, (combat_enemy_count)
    cp #2
    ret c                              ;; only slot 0 exists, nothing to pace

    ld b, #GC_ENEMY_TURN_DELAY
    call gc_wait_pumped                ;; pumps gc_hit_anim_tick — see its
                                        ;; own comment for why plain
                                        ;; sys_util_delay isn't safe here
    jr gret_slot1

gret_skip0:
    ld a, (combat_enemy_count)
    cp #2
    ret c                              ;; only slot 0 exists

gret_slot1:
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    ret z                              ;; slot 1 already dead
    ld ix, #(ec_state+sizeof_ec)
    call gc_run_one_enemy_turn
    ld c, #ENEMY_PAIR_X1
    call gc_erase_intention_icon      ;; already acted: clear its icon
    call game_combat_draw_hud          ;; show slot 1's action too
    jp game_combat_draw_topbar         ;; keep the topbar's life/gold in sync

;;-----------------------------------------------------------------
;; gc_erase_intention_slot0 / gc_erase_intention_icon (internal)
;;   Blanks the intention icon+number badge for one enemy — used right
;;   after that enemy's own turn resolves (its "upcoming move" just
;;   happened, showing it any longer is stale/misleading) and when a slot
;;   dies (gc_erase_enemy_slot_visuals). _slot0 picks the right X for
;;   single-enemy (ENEMY_X) vs pair (ENEMY_PAIR_X0) layouts; slot 1 only
;;   exists in pair mode so callers pass ENEMY_PAIR_X1 directly.
;;   Modified: AF, BC, DE, HL
gc_erase_intention_slot0:
    ld a, (combat_enemy_count)
    cp #2
    ld c, #ENEMY_X
    jr nz, geis0_go
    ld c, #ENEMY_PAIR_X0
geis0_go:
gc_erase_intention_icon:              ;; input: C = this slot's X
    ld b, #COMBAT_INTENT_Y
    ld d, #10
    ld e, #8                          ;; icon (S_SMALL_ICONS_WIDTH=4) + up
                                       ;; to 2-digit number (2*S_SMALL_
                                       ;; NUMBERS_WIDTH=4) — was 16, double
                                       ;; the actual content
    jp gc_erase_row

;;-----------------------------------------------------------------
;; gc_run_one_enemy_turn (internal)
;;   Runs the CURRENT pattern step of the enemy at IX against pc_state, then
;;   advances/wraps IX's own turn_index. Input: IX = this enemy's ec_state
;;   slot base. Modified: AF, BC, DE, HL, IX, IY
gc_run_one_enemy_turn:
    call gc_decay_status               ;; Debilidad/Vulnerable tick down by 1
                                        ;; at the START of the owner's own
                                        ;; turn (DESIGN.md) — was never
                                        ;; decaying at all (user-reported bug)
    call gc_poison_damage               ;; Poison damage, at the START of
                                        ;; this enemy's own turn — may kill
                                        ;; it before it gets to act (its stack
                                        ;; only shrinks at the END of this
                                        ;; same turn, see gc_poison_decay below)
    ld a, cbt_life(ix)
    or a
    jr nz, grot_alive
    call gc_erase_dead_enemies         ;; poison finished it off — never
    ret                                 ;; reaches its own attack step;
                                         ;; game_combat_end_turn's later
                                         ;; gc_check_end call (after the whole
                                         ;; enemy turn resolves) declares
                                         ;; victory the normal way
grot_alive:
    ld a, ec_enemy_id(ix)
    add a, a                          ;; *2, word table
    ld hl, #gc_enemy_pattern_table
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                        ;; de = this enemy's pattern array

    ld a, ec_turn_index(ix)
    add a, a                          ;; *2, word entries
    ld l, a
    ld h, #0
    add hl, de                        ;; hl = &pattern[turn_index]
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                         ;; hl = bytecode for this step
    ld a, (hl)                        ;; peek: only OP_DAMAGE steps get a
    cp #OP_DAMAGE                     ;; hit flash + floating number, not
    jr nz, gret1_not_atk               ;; the OP_BLOCK/OP_APPLY_STATUS ones
    ld a, #1
    jr gret1_flag_set
gret1_not_atk:
    xor a
gret1_flag_set:
    ld (gc_hit_is_atk), a

    xor a                              ;; OP_STEAL_GOLD peek — sys_bytecode_
    ld (gc_steal_amount), a            ;; run itself treats this op as an
    ld a, (hl)                         ;; inert no-op (sys/ can't touch game/
    cp #OP_STEAL_GOLD                  ;; run.s's run_gold), so the actual
    jr nz, gret1_no_steal               ;; gold loss is applied here, after
    inc hl                              ;; running the step, from the SAME
    ld a, (hl)                          ;; value byte the interpreter skips
    dec hl                              ;; (leave HL pointing at the opcode,
    ld (gc_steal_amount), a             ;; unmoved, for sys_bytecode_run below)
gret1_no_steal:

    ld iy, #pc_state
    call sys_bytecode_run             ;; ix (self) unchanged, already set by caller

    ld a, (gc_hit_is_atk)
    or a
    jr z, gret1_no_flash
    ld b, #PLAYER_Y
    ld c, #PLAYER_X
    ld a, (sys_bytecode_last_damage)
    call gc_hit_anim_start             ;; no-op internally if damage is 0
gret1_no_flash:

    ld a, (gc_steal_amount)
    or a
    call nz, gc_apply_steal_gold

    call gc_poison_decay               ;; end of this enemy's own turn:
                                        ;; poison stack shrinks by 1

    ld a, ec_enemy_id(ix)
    ld hl, #gc_enemy_pattern_len
    ld e, a
    ld d, #0
    add hl, de
    ld b, (hl)                        ;; b = pattern length for this enemy
    ld a, ec_turn_index(ix)
    inc a
    cp b
    jr c, gret1_store
    xor a
gret1_store:
    ld ec_turn_index(ix), a
    ret

;;-----------------------------------------------------------------
;;
;; game_combat_draw_intention
;;
;;  See combat.h.s.
;;
game_combat_draw_intention::
    ld a, (combat_enemy_count)
    cp #2
    jr z, gdi_pair

    ld ix, #ec_state
    ld a, #ENEMY_X
    ld c, a
    jp gc_draw_one_intention

gdi_pair:
    ld a, (ec_state+ec_life)
    or a
    jr z, gdi_pair_slot1        ;; slot 0 dead, skip its intention
    ld ix, #ec_state
    ld a, #ENEMY_PAIR_X0
    ld c, a
    call gc_draw_one_intention
gdi_pair_slot1:
    ld a, (ec_state+sizeof_ec+ec_life)
    or a
    ret z                       ;; slot 1 dead, skip its intention
    ld ix, #(ec_state+sizeof_ec)
    ld a, #ENEMY_PAIR_X1
    ld c, a
    jp gc_draw_one_intention

;;-----------------------------------------------------------------
;; gc_status_type_to_icon (internal)
;;   Input: A = STATUS_* id (sys/bytecode.h.s). Output: A = matching ICON_*
;;   (config.h.s), for OP_APPLY_STATUS intentions (e.g. elite's "weak 3").
;;   Modified: AF
;;-----------------------------------------------------------------
;; gc_decay_status (internal)
;;   Debilidad/Vulnerable tick down by 1 (floor 0) at the start of the
;;   owner's own turn — Fuerza/Destreza are permanent for the whole combat
;;   (DESIGN.md) and never decay; Veneno isn't applied by any card/enemy
;;   yet, left alone for now. Input: IX = entity (pc_state or an ec_state
;;   slot). Modified: AF
gc_decay_status:
    ld a, cbt_status_weak(ix)
    or a
    jr z, gds_vuln
    dec a
    ld cbt_status_weak(ix), a
gds_vuln:
    ld a, cbt_status_vuln(ix)
    or a
    ret z
    dec a
    ld cbt_status_vuln(ix), a
    ret

;;-----------------------------------------------------------------
;; gc_poison_damage / gc_poison_decay (internal)
;;   Poison damage-over-time, split per user direction: damage lands at the
;;   START of the owner's own turn, the stack only shrinks at the END of
;;   that same turn (two separate moments, not both at once) — matches
;;   DESIGN.md/StS-style Poison. Was entirely unimplemented before this —
;;   OP_APPLY_STATUS(_ALL) only ever incremented the counter; nothing ever
;;   consumed it (user-reported: "el veneno no disminuye la vida... ni se
;;   reduce su número").
;;   Input: IX = entity (pc_state or an ec_state slot)
;;   Modified: AF (gc_poison_damage also: B)
gc_poison_damage:
    ld a, cbt_status_poison(ix)
    or a
    ret z
    ld b, a                        ;; b = poison damage to deal
    ld a, cbt_life(ix)
    cp b
    jr nc, gpd_ok
    xor a
    ld cbt_life(ix), a
    ret
gpd_ok:
    sub b
    ld cbt_life(ix), a
    ret

gc_poison_decay:
    ld a, cbt_status_poison(ix)
    or a
    ret z
    dec a
    ld cbt_status_poison(ix), a
    ret

gc_status_type_to_icon:
    cp #STATUS_POISON
    jr nz, gsti_1
    ld a, #ICON_POISON
    ret
gsti_1:
    cp #STATUS_WEAK
    jr nz, gsti_2
    ld a, #ICON_WEAK
    ret
gsti_2:
    cp #STATUS_VULN
    jr nz, gsti_3
    ld a, #ICON_VULNERABLE
    ret
gsti_3:
    cp #STATUS_STR
    jr nz, gsti_4
    ld a, #ICON_FORCE
    ret
gsti_4:
    ld a, #ICON_DEXTERITY     ;; only remaining type, STATUS_DEX
    ret

;;-----------------------------------------------------------------
;; gc_compute_effective_atk / gc_compute_effective_blk (internal)
;;   Input: IX = source (buffs/debuffs come from the ATTACKER's own status —
;;   Fuerza/Debilidad for damage, Destreza for block, per DESIGN.md), A =
;;   base value. Output: A = effective value, gc_eff_color = pen 9 (green,
;;   FW_GREEN) if increased, pen 4 (bright red, FW_BRIGHT_RED) if decreased, pen 15
;;   (white) if unchanged. Mirrors sys/bytecode.s's sbc_apply_damage
;;   Fuerza/Debilidad math (vuln is target-side, deliberately not folded in
;;   here — this is "what will MY attack/block be", not "how will the
;;   target's own modifiers change what they receive").
;;   Modified: AF, BC
gc_compute_effective_atk:
    ld (gc_eff_base), a
    add a, cbt_status_str(ix)
    ld b, a                        ;; b = after Fuerza
    ld a, cbt_status_weak(ix)
    or a
    jr z, gcea_w_done
    ld a, b
    srl a
    srl a                          ;; a = total/4
    ld c, a
    ld a, b
    sub c
    ld b, a                        ;; total -= total/4 (Debilidad)
gcea_w_done:
    ld a, (gc_eff_base)
    jr gc_eff_color_from_compare

;;-----------------------------------------------------------------
;; gc_compute_incoming_atk (internal)
;;   Like gc_compute_effective_atk, but also folds in the TARGET's
;;   Vulnerable (+daño recibido, DESIGN.md) — same full formula as
;;   sys/bytecode.s's sbc_apply_damage (Fuerza/Debilidad from IX, Vulnerable
;;   from IY). Used by the card description, which — unlike the enemy
;;   intention — usually has a concrete resolved target to show the real
;;   incoming number for (e.g. "2 Vulnerable on the enemy" should turn a
;;   card's damage green even with no Fuerza/Debilidad involved).
;;   Input: IX = attacker, IY = target, A = base value.
;;   Modified: AF, BC
;;-----------------------------------------------------------------
;; gc_resolve_current_target (internal)
;;   IY = the enemy slot a single-target attack would hit RIGHT NOW — same
;;   resolution as game_combat_play_selected's gcps_target_ok/gcps_target_
;;   alive (combat_target_sel in two-enemy fights, falling back to whichever
;;   slot is actually alive). Preserves A/B/C/D/E — only clobbers IY and F.
;;   Input: none. Output: IY. Modified: F, IY
gc_resolve_current_target:
    push af
    ld iy, #ec_state
    ld a, (combat_enemy_count)
    cp #2
    jr nz, grct_ok
    ld a, (combat_target_sel)
    or a
    jr z, grct_ok
    ld iy, #(ec_state+sizeof_ec)
grct_ok:
    ld a, ec_life(iy)
    or a
    jr nz, grct_alive
    ld iy, #ec_state
    ld a, ec_life(iy)
    or a
    jr nz, grct_alive
    ld iy, #(ec_state+sizeof_ec)
grct_alive:
    pop af
    ret

gc_compute_incoming_atk:
    ld (gc_eff_base), a
    add a, cbt_status_str(ix)
    ld b, a
    ld a, cbt_status_weak(ix)
    or a
    jr z, gcia_w_done
    ld a, b
    srl a
    srl a
    ld c, a
    ld a, b
    sub c
    ld b, a
gcia_w_done:
    ld a, cbt_status_vuln(iy)
    or a
    jr z, gcia_v_done
    ld a, b
    srl a
    ld c, a
    ld a, b
    add a, c
    ld b, a
gcia_v_done:
    ld a, (gc_eff_base)
    jp gc_eff_color_from_compare

gc_compute_effective_blk:
    ld (gc_eff_base), a
    ld b, a
    ld a, cbt_status_dex(ix)
    add a, b
    ld b, a                        ;; b = effective (Destreza only)
    ld a, (gc_eff_base)
    ;; fall through

;; Shared tail: A = base, B = effective. Sets gc_eff_color, returns A = B.
gc_eff_color_from_compare:
    cp b
    jr z, gecfc_same
    jr c, gecfc_up                 ;; base < effective: increased
    ld a, #4                       ;; base > effective: decreased — bright
                                    ;; red (FW_BRIGHT_RED), matches the hit-
                                    ;; animation's own red convention — plain
                                    ;; pen 3 (Red) looked washed-out/pink
    jr gecfc_set
gecfc_up:
    ld a, #9                       ;; green
    jr gecfc_set
gecfc_same:
    ld a, #15                      ;; white — unchanged
gecfc_set:
    ld (gc_eff_color), a
    ld a, b
    ret

;;-----------------------------------------------------------------
;; gc_draw_one_intention (internal)
;;   Shows the upcoming pattern step for the enemy at IX. Input: IX = that
;;   enemy's ec_state slot base, C = x (bytes). Modified: AF, BC, DE, HL
gc_draw_one_intention:
    ld a, c
    ld (gc_intent_x), a

    ld a, ec_enemy_id(ix)
    add a, a
    ld hl, #gc_enemy_pattern_table
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                        ;; de = this enemy's pattern array

    ld a, ec_turn_index(ix)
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
    cp #OP_DAMAGE
    jr z, gdoi_atk
    cp #OP_BLOCK
    jr z, gdoi_blk
    cp #OP_APPLY_STATUS
    jr z, gdoi_status
    cp #OP_STEAL_GOLD
    jr z, gdoi_gold
    ret                                ;; other opcodes not shown yet (patterns don't use them)
gdoi_gold:
    ld a, (hl)                        ;; OP_STEAL_GOLD: op,val,END — plain
    ld (gc_intent_val), a             ;; value, no Fuerza/Debilidad-style
    ld a, #15                         ;; effective-value math applies to gold
    ld (gc_eff_color), a              ;; (white, like a status stack count)
    ld a, #ICON_GOLD
    jr gdoi_build
gdoi_atk:
    ld a, (hl)                        ;; OP_DAMAGE/OP_BLOCK: op,val,END — value
    call gc_compute_effective_atk     ;; right after the opcode; ix = this
    ld (gc_intent_val), a             ;; enemy, still valid from the caller
    ld a, #ICON_ATTACK
    jr gdoi_build
gdoi_blk:
    ld a, (hl)
    call gc_compute_effective_blk
    ld (gc_intent_val), a
    ld a, #ICON_SHIELD
    jr gdoi_build
gdoi_status:
    ld a, (hl)                        ;; OP_APPLY_STATUS: op,type,val,END —
    ld (gc_intent_status_type), a     ;; type byte first, then value
    inc hl
    ld a, (hl)
    ld (gc_intent_val), a
    ld a, #15                         ;; status stack count: always white,
    ld (gc_eff_color), a              ;; no base value to compare against
    ld a, (gc_intent_status_type)
    call gc_status_type_to_icon
gdoi_build:
    ld (gc_stat_icon), a

    ;; width = icon (4B) + 1 or 2-digit number (2 or 4B), floored against
    ;; whatever THIS slot's intention last actually drew (gc_hud_intent_w0/
    ;; w1) so a shrinking value (e.g. last turn showed "12", this turn
    ;; shows "3") doesn't leave a stale digit behind — same risk/fix as
    ;; the HUD status-badge erases (game_combat_draw_hud).
    ld a, (gc_intent_val)
    cp #10
    ld a, #6
    jr c, gdoi_width_done
    ld a, #8
gdoi_width_done:
    ld (gc_intent_new_w), a

    push ix
    pop hl
    ld bc, #(ec_state+sizeof_ec)
    or a
    sbc hl, bc
    ld hl, #gc_hud_intent_w0
    jr nz, gdoi_slot_done
    ld hl, #gc_hud_intent_w1
gdoi_slot_done:
    ld a, (hl)
    ld b, a
    ld a, (gc_intent_new_w)
    cp b
    jr nc, gdoi_have_max               ;; new >= stored: keep new (in a)
    ld a, b                            ;; stored > new: use stored
gdoi_have_max:
    ld e, a                            ;; e = erase width
    ld a, (gc_intent_new_w)
    ld (hl), a                         ;; stash new width as next call's floor

    ld b, #COMBAT_INTENT_Y
    ld a, (gc_intent_x)
    ld c, a
    ld d, #10
    call gc_erase_row

    ld b, #COMBAT_INTENT_Y
    ld a, (gc_intent_x)
    ld c, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    push de                         ;; save screen dest across the bank copy

    ;; icon art lives in extra-RAM ICONS_BANK — copy the selected frame
    ;; into the resident _icons_buf first. sys_mem_copy_from_bank clobbers
    ;; DE, so the screen dest was stashed above (cf. gc_draw_card).
    ld hl, #0
    ld de, #S_SMALL_ICONS_FRAME_BYTES
    ld a, (gc_stat_icon)
    or a
    jr z, gdoi_off_done
gdoi_off_loop:
    add hl, de
    dec a
    jr nz, gdoi_off_loop
gdoi_off_done:
    ld de, #(0x4000 + ICONS_BANK_OFF)
    add hl, de                      ;; hl = banking-window addr of this frame

    ld de, #_icons_buf
    ld bc, #S_SMALL_ICONS_FRAME_BYTES
    ld a, #ICONS_BANK
    call sys_mem_copy_from_bank

    pop de                          ;; de = screen dest (restored)
    ld hl, #_icons_buf
    ld c, #S_SMALL_ICONS_WIDTH
    ld b, #S_SMALL_ICONS_HEIGHT
    call cpct_drawSprite_asm

    ld a, (gc_intent_x)
    add a, #S_SMALL_ICONS_WIDTH
    ld (gc_stat_x), a
    ld a, #(COMBAT_INTENT_Y+1)         ;; 1px lower than the icon — lined up
    ld (gc_stat_num_y), a              ;; flush with it looked off (user-reported)

    ;; decompose gc_intent_val into tens/units — some patterns (elite/boss)
    ;; hit >=10, sys_text_draw_small_char_number only draws a single digit
    ;; (0-9), so a bare call there silently drew garbage/nothing for those
    ld a, (gc_intent_val)
    ld (gc_stat_units), a
    xor a
    ld (gc_stat_tens), a
gdoi_tens_loop:
    ld a, (gc_stat_units)
    cp #10
    jr c, gdoi_tens_done
    sub #10
    ld (gc_stat_units), a
    ld a, (gc_stat_tens)
    inc a
    ld (gc_stat_tens), a
    jr gdoi_tens_loop
gdoi_tens_done:
    ld a, (gc_stat_tens)
    or a
    jr z, gdoi_single_digit
    ld a, (gc_eff_color)
    ld b, a
    ld a, (gc_stat_tens)
    call gc_draw_small_digit_at
    ld a, (gc_stat_x)
    add a, #S_SMALL_NUMBERS_WIDTH
    ld (gc_stat_x), a
    jr gdoi_units_only
gdoi_single_digit:
    ld a, (gc_stat_x)                  ;; single digit: shift right by one
    add a, #S_SMALL_NUMBERS_WIDTH      ;; digit-width to right-align with a
    ld (gc_stat_x), a                  ;; 2-digit value's units position
gdoi_units_only:
    ld a, (gc_eff_color)
    ld b, a
    ld a, (gc_stat_units)
    call gc_draw_small_digit_at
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

    ld ix, #pc_state
    call gc_poison_decay               ;; end of the player's own turn:
                                        ;; poison stack shrinks by 1 (the
                                        ;; damage itself already landed at
                                        ;; the START of this same turn, see
                                        ;; gc_poison_damage below)

    ld hl, #gc_turn_s_enemy
    call gc_show_banner

    xor a
    ld (ec_state+ec_block), a         ;; enemy's block resets at the START of
                                       ;; its own turn — must happen BEFORE it
                                       ;; acts, not after (was wiping out any
                                       ;; block the enemy's own turn just gave
                                       ;; it, e.g. Limo Acido's "Bloquea 6"
                                       ;; step — user-reported bug)
    ld (ec_state+sizeof_ec+ec_block), a ;; also slot 1 (two-enemy encounters)
                                         ;; — harmless write if unused
    call gc_run_enemy_turn

    ld hl, #gc_turn_s_end
    call gc_show_banner

    xor a
    ld (pc_state+pc_block), a         ;; player's block resets at the start of
                                       ;; THEIR next turn — after protecting
                                       ;; against the attack that just landed
    ld a, (pc_state+pc_energy_max)
    ld (pc_state+pc_energy), a

    ld ix, #pc_state
    call gc_poison_damage              ;; Poison damage, at the START of the
                                        ;; player's own turn (its stack
                                        ;; already shrank at the END of this
                                        ;; SAME turn, see the top of this
                                        ;; function — gc_poison_decay)
    call gc_decay_status               ;; Debilidad/Vulnerable tick down by 1
                                        ;; at the start of the player's own turn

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
    call game_combat_draw_hud
    call game_combat_draw_topbar      ;; keep the topbar's life/gold in sync

    ld hl, #gc_turn_s_player
    jp gc_show_banner

;;-----------------------------------------------------------------
;;
;; game_combat_draw_piles
;;
;;  See combat.h.s.
;;
game_combat_draw_piles::
    ld b, #COMBAT_PILES_Y            ;; self-erasing (no longer covered by
    ld c, #4                          ;; gc_erase_hand_area) — only called
    ld d, #9                          ;; where a count actually changes, not
    ld e, #16                         ;; on every card-selection move
    call gc_erase_row                 ;; c=4: was 2, +2 bytes (4px) right —
                                       ;; per user direction, all pile texts
                                       ;; except energy moved right
    ld hl, #gc_piles_s_deck
    ld de, #gc_hud_buf
    call sys_text_str_copy
    ld a, (combat_deck_count)
    call gc_num2asc
    xor a
    ld (de), a
    cpctm_screenPtr_asm de, 0xC000, 4, COMBAT_PILES_Y
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string

    ld b, #COMBAT_PILES_Y
    ld c, #22                         ;; was 20, +2 bytes (4px)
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
    cpctm_screenPtr_asm de, 0xC000, 22, COMBAT_PILES_Y
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string

    ld b, #COMBAT_PILES_Y
    ld c, #40                         ;; was 38, +2 bytes (4px)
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
    cpctm_screenPtr_asm de, 0xC000, 40, COMBAT_PILES_Y
    ld hl, #gc_hud_buf
    ld c, #0
    call sys_text_draw_string

    ld b, #COMBAT_PILES_Y
    ld c, #57
    ld d, #9
    ld e, #14                         ;; "NRG:" (8B) + 1-digit energy (2B) +
                                       ;; "/" (2B) + 1-digit max (2B) —
                                       ;; energy is fixed at 3/turn (DESIGN.md,
                                       ;; no relic system yet), always single
                                       ;; digit. Was 23 (3-digit worst case).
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
    cpctm_screenPtr_asm de, 0xC000, 57, COMBAT_PILES_Y
    ld hl, #gc_hud_buf
    ld c, #2                          ;; colour index 2 = orange (sys/text.s's
                                       ;; _swapColors — unverified for this
                                       ;; project's palette like the other
                                       ;; non-white rows there, watch for it
                                       ;; rendering wrong in the emulator)
    call sys_text_draw_string
    ret


;;-----------------------------------------------------------------
;; game_debug_force_enemy
;;   Only exists when DEBUG_ENABLED=1 (game/debug.h.s) — zero bytes
;;   otherwise. Overrides whatever game_combat_init's own random
;;   selection just picked, forcing ec_state to a specific enemy (or
;;   pair) for deterministic testing. Called from game/debug.s right
;;   after game_combat_init.
;;   Input: A = slot 0 enemy id, B = 1 to also force a slot 1 (pair
;;          fight), C = slot 1 enemy id (only read if B=1)
;;   Modified: AF, BC, DE, HL, IX
;;-----------------------------------------------------------------
.if DEBUG_ENABLED
game_debug_force_enemy::
    push bc
    ld ix, #ec_state
    ld c, #0
    call gci_init_enemy_slot
    pop bc
    ld a, b
    or a
    jr z, gdfe_single
    ld a, c                            ;; slot 1's id, stashed in C
    ld ix, #(ec_state+sizeof_ec)
    ld c, #1
    call gci_init_enemy_slot
    ld a, #2
    ld (combat_enemy_count), a
    ret
gdfe_single:
    ld a, #1
    ld (combat_enemy_count), a
    ret
.endif
