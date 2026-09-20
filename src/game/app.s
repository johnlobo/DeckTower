;; DeckTower application adapter consumed by the generic bootstrap in main.s.
;; Boots into the main menu (game/menu.s) — see TECH.md.
.module game_app

.include "cpctelera.h.s"
.include "globals.inc"
.include "game/map.h.s"
.include "game/combat.h.s"
.include "game/menu.h.s"
.include "game/debug.h.s"
.include "game/inventory.h.s"
.include "game/reward.h.s"       ;; reward_potion_dropped/reward_potion_id
                                  ;; set by the Task 8 drop roll below
.include "game/potions_data.h.s" ;; POTIONS_COUNT — random potion id pick

;; Version marker, drawn on screen every frame (see game_app_draw_version).
;; Bump on every significant change (see CLAUDE.md conventions in model01/DeckHero).

.area _DATA

_game_version_string: .asciz " DECKTOWER V.262"

;; 0=map, 1=combat, 2=reward, 4=rest, 5=event, 6=chest, 7=market,
;; APP_STATE_MENU(8)=main menu (game/menu.h.s). Debounced separately from
;; every screen's own key handling since it's app.s that owns the
;; transition.
_app_state::       .db 0   ;; public — game/combat.s's abandon-combat Esc
                            ;; handler (and a real defeat) both route
                            ;; through gau_defeat back to the main menu now,
                            ;; not straight to the map — see gau_defeat
_app_space_locked:: .db 0

gab_s_loaded: .asciz "GAME LOADED"
gab_s_start:  .asciz "PRESS ANY KEY TO START"

.area _CODE

;;-----------------------------------------------------------------
;;
;; game_app_init
;;
;;  Sets the hardware palette, registers the font, and generates/draws the
;;  first level's map.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
game_app_init::
   ld hl, #_g_palette0
   ld de, #16
   call cpct_setPalette_asm

   ld hl, #_s_font_0
   call sys_text_init

   call sys_sound_init

   call gau_boot_prompt               ;; "GAME LOADED / PRESS ANY KEY" —
                                       ;; seeds the RNG off real human
                                       ;; reaction time (see its own comment)
                                       ;; BEFORE anything below calls
                                       ;; sys_util_get_random_number (map
                                       ;; gen, run/deck setup)

   call game_combat_init_background   ;; one-time: copy the shared node-
                                       ;; screen tileset out of its bank
                                       ;; (see its own comment, game/
                                       ;; combat.s) — never runs again. Must
                                       ;; run before game_menu_start: its
                                       ;; MAZO/AYUDA sub-screens use the
                                       ;; generic background too.

   call game_menu_start               ;; boots into the main menu now,
                                       ;; instead of straight into a fresh
                                       ;; run — JUGAR (game/menu.s) is the
                                       ;; only place game_run_init_new/
                                       ;; game_combat_init/game_map_init run

.if DEBUG_ENABLED
   call game_debug_apply              ;; see game/debug.h.s. Overrides
                                       ;; state and jumps straight into
                                       ;; DEBUG_TARGET, past the menu —
                                       ;; runs LAST, after every normal
                                       ;; boot step above. Compiles to
                                       ;; nothing when disabled (the
                                       ;; default) — not even this call is
                                       ;; emitted.
.endif
   ret

;;-----------------------------------------------------------------
;;
;; game_app_update
;;
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_app_update::
   ld a, (inventory_state)
   cp #INVENTORY_STATE_OPEN
   jr nz, gau_normal_dispatch
   call game_inventory_update
   jp gau_common
gau_normal_dispatch:
   ld a, (_app_state)
   or a
   jr z, gau_map
   cp #2
   jr z, gau_reward
   cp #4
   jr z, gau_rest
   cp #5
   jr z, gau_event
   cp #6
   jr z, gau_chest
   cp #7
   jr z, gau_market
   cp #APP_STATE_MENU
   jr z, gau_menu
   jp gau_combat

gau_menu:
   call game_menu_update
   jp gau_common

gau_reward:
   call game_reward_update
   jp gau_common

gau_rest:
   call game_rest_update
   jp gau_common

gau_event:
   call game_event_update
   jp gau_common

gau_chest:
   call game_chest_update
   jp gau_common

gau_market:
   call game_market_update
   jp gau_common

gau_map:
   call game_map_update

   ld hl, #Key_Space
   call cpct_isKeyPressed_asm
   or a
   jp z, gau_space_unlock
   ld a, (_app_space_locked)
   or a
   jp nz, gau_common            ;; still held from the last press, ignore
   ld a, #1
   ld (_app_space_locked), a
   call game_map_get_target_type    ;; a = node type of the selected candidate
   ld (combat_encounter_type), a
   cp #NODE_COMBAT
   jr z, gau_enter_combat
   cp #NODE_ELITE
   jr z, gau_enter_combat
   cp #NODE_BOSS
   jr z, gau_enter_combat
   cp #NODE_REST
   jr z, gau_enter_rest
   cp #NODE_EVENT
   jr z, gau_enter_event
   cp #NODE_CHEST
   jr z, gau_enter_chest
   jp game_market_start             ;; only remaining case reachable here:
                                     ;; NODE_MARKET — real screen (game/
                                     ;; market.s), sets its own _app_state
gau_enter_rest:
   jp game_rest_start               ;; real screen (game/rest.s) — sets its
                                     ;; own _app_state
gau_enter_event:
   jp game_event_start              ;; real screen (game/event.s) — sets its
                                     ;; own _app_state
gau_enter_chest:
   jp game_chest_start              ;; real screen (game/chest.s) — sets its
                                     ;; own _app_state
gau_enter_combat:
   ld a, #1
   ld (_app_state), a
   call game_combat_init            ;; picks the matching enemy — must run
                                     ;; HERE (not at the post-fight reset) so
                                     ;; it reads combat_encounter_type fresh,
                                     ;; for the node actually being entered
   call game_combat_draw_background   ;; replaces sys_render_clear_front_buffer
                                       ;; — the tilemap covers every pixel of
                                       ;; the screen already, nothing left to
                                       ;; clear (see game/combat.s)
   call game_combat_draw_topbar
   call game_draw_potion_slots
   call game_combat_draw_actors
   call game_combat_render_hand
   call game_combat_draw_desc
   call game_combat_draw_piles
   call game_combat_draw_intention
   call game_combat_draw_target_arrow
   call game_combat_draw_hud
   ld hl, #gc_turn_s_player
   call gc_show_banner
   jp gau_common
gau_space_unlock:
   xor a
   ld (_app_space_locked), a
   jp gau_common
gau_combat:
   call gc_hit_anim_tick           ;; non-blocking hit-flash/damage-number
                                    ;; animation — advances one step per
                                    ;; call if its own timer says it's due,
                                    ;; cheap early-exit otherwise. Ticked
                                    ;; every frame regardless of combat_over
                                    ;; so a still-rising number finishes
   ld a, (combat_abandon)          ;; Esc->Y in combat: treat exactly like a
   or a                             ;; defeat (fresh run + fresh map). combat.s
   jr nz, gau_defeat                ;; only sets the flag, never calls into map
   ld a, (combat_over)
   or a
   jr nz, gau_combat_over
   call game_combat_hand_update    ;; HUD stays visible on screen, but only
                                    ;; redraws when a play actually changes it
                                    ;; (game_combat_play_selected) — redrawing
                                    ;; every frame regardless flickered
   jp gau_common
gau_combat_over:
   call cpct_isAnyKeyPressed_asm   ;; VICTORY/DEFEATED is on screen — any key
   jp z, gau_common                ;; returns to the map, per user direction
                                    ;; (was Space-only). No debounce
                                    ;; lock needed: this branch is only
                                    ;; reachable while combat_over=1, and the
                                    ;; transition below clears app_state in
                                    ;; the SAME frame it fires, so it can't
                                    ;; re-fire before the next frame lands on
                                    ;; the map branch instead. (A lock var
                                    ;; here was tried and got stuck at 1
                                    ;; forever after the first use, freezing
                                    ;; every later victory screen — its own
                                    ;; reset path was only reachable from
                                    ;; this same branch, which the map screen
                                    ;; never visits again once state flips.)
   ld a, #1
   ld (_app_space_locked), a        ;; lock the map's own Space check —
                                     ;; otherwise this same held press would
                                     ;; immediately re-enter combat next frame

   ld a, (pc_state+pc_life)
   or a                              ;; 0 = player died = defeat. (NOT
   jr z, gau_defeat                  ;; ec_state's life — with two-enemy
                                      ;; encounters that's only slot 0, which
                                      ;; can be 0 while slot 1 is still alive
                                      ;; and the player actually lost)
   call game_map_confirm_move       ;; won: step onto the node just fought...
   call game_map_mark_visited       ;; ...and mark it visited (footprint icon)

   ;; Potion drop roll (Task 8, final task): 25%/50%/100% normal/elite/
   ;; boss, per design spec. Skipped entirely if the inventory is already
   ;; full — no potion option offered, nothing else changes (SKIP still
   ;; there as before). reward_potion_dropped/reward_potion_id (game/
   ;; reward.s's _DATA) are read by game_reward_start right after this,
   ;; so they're always set fresh here, every single win — no stale value
   ;; can survive between two reward screens.
   xor a
   ld (reward_potion_dropped), a
   ld a, (run_potion_count)
   cp #POTION_INVENTORY_MAX
   jr nc, gau_reward_go             ;; full: no drop, flag stays 0

   ld a, (combat_encounter_type)
   cp #NODE_BOSS
   jr z, gau_potion_drop            ;; boss: always drops, no roll needed
   cp #NODE_ELITE
   jr z, gau_potion_roll_elite

   ld a, #99                        ;; normal: 25% (roll 0-99, drop if <25)
   call sys_util_get_random_number
   cp #25
   jr nc, gau_reward_go
   jr gau_potion_drop

gau_potion_roll_elite:
   ld a, #99                        ;; elite: 50% (roll 0-99, drop if <50)
   call sys_util_get_random_number
   cp #50
   jr nc, gau_reward_go

gau_potion_drop:
   ld a, #(POTIONS_COUNT-1)         ;; random potion id, 0..POTIONS_COUNT-1
   call sys_util_get_random_number
   ld (reward_potion_id), a
   ld a, #1
   ld (reward_potion_dropped), a

gau_reward_go:
   ;; Reward screen after every win — safe to always show one here now:
   ;; this branch is ONLY reached via real combat (gau_map routes MARKET/
   ;; REST/EVENT/CHEST to their own real screens instead, never to combat),
   ;; so combat_encounter_type is always COMBAT/ELITE/BOSS by the time
   ;; execution gets here.
   jp game_reward_start             ;; sets _app_state=2 and draws its own
                                     ;; screen — the map's own full redraw
                                     ;; happens once the reward is resolved
                                     ;; (game_reward_update), not here
gau_defeat:
   call game_menu_start              ;; run over (Esc->Y abandon, or a real
                                      ;; defeat) — back to the main menu now,
                                      ;; not straight to a fresh map. JUGAR
                                      ;; is what actually starts the next
                                      ;; run (game/menu.s's mnu_start_game);
                                      ;; nothing needs resetting here.
   jp gau_common
gau_common:
   call cpct_waitVSYNC_asm
   ret

;;-----------------------------------------------------------------
;; gau_boot_prompt (internal)
;;   Shows "GAME LOADED / PRESS ANY KEY TO START" and blocks until a key is
;;   pressed, then seeds the RNG (sys_util_seed_random) at that exact
;;   moment. Real human reaction time is the only genuine source of entropy
;;   available on the CPC (no RTC, no hardware noise source) — seeding at a
;;   FIXED point right after boot (what this used to do) is fully
;;   deterministic in an emulator: same code, same cycle counts, same
;;   nInterrupt value, every single run (user-reported: map layout and the
;;   first reward's cards were IDENTICAL every boot). Waiting on a keypress
;;   the player controls is what actually varies.
;;   Modified: AF, BC, DE, HL
;;
gau_boot_prompt:
   call sys_render_clear_front_buffer

    call game_app_draw_version       ;; version only ever shown here now —
                                     ;; was redrawn every frame on the map
                                     ;; screen too, per user direction that's
                                     ;; gone now

    ld hl, #gab_s_loaded
   call sys_text_str_length
   add a, a
   ld b, a
   ld a, #80
   sub b
   srl a
   ld c, a
   ld b, #88                        ;; vertically centred pair (200px screen,
                                     ;; ~24px block: 88 and 103, FONT_HEIGHT=9)
   ld de, #0xC000
   call cpct_getScreenPtr_asm
   ex de, hl
   ld hl, #gab_s_loaded
   ld c, #0
   call sys_text_draw_string

   ld hl, #gab_s_start
   call sys_text_str_length
   add a, a
   ld b, a
   ld a, #80
   sub b
   srl a
   ld c, a
   ld b, #103
   ld de, #0xC000
   call cpct_getScreenPtr_asm
   ex de, hl
   ld hl, #gab_s_start
   ld c, #0
   call sys_text_draw_string

gabp_wait:
   call cpct_waitVSYNC_asm
   call cpct_isAnyKeyPressed_asm
   or a
   jr z, gabp_wait

   call sys_util_seed_random
   jp sys_render_clear_front_buffer

;;-----------------------------------------------------------------
;;
;; game_app_draw_version
;;
;;  Draws the version string — called once, from gau_boot_prompt, so it only
;;  ever shows on the "GAME LOADED / PRESS ANY KEY" boot screen (per user
;;  direction; used to also redraw every frame on the map screen).
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_app_draw_version:
   cpctm_screenPtr_asm de, 0xC000, 0, 2   ;; x=0 bytes, y=2 px, near the top
   ld hl, #_game_version_string
   ld c, #0                        ;; colour index into _swapColors (0 = bright white slot)
   call sys_text_draw_string
   ret
