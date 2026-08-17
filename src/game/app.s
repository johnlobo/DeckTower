;; DeckTower application adapter consumed by the generic bootstrap in main.s.
;; No menu/combat yet — boots straight into the map screen (see TECH.md).
.module game_app

.include "cpctelera.h.s"
.include "globals.inc"
.include "game/map.h.s"
.include "game/combat.h.s"

;; Version marker, drawn on screen every frame (see game_app_draw_version).
;; Bump on every significant change (see CLAUDE.md conventions in model01/DeckHero).

.area _DATA

_game_version_string: .asciz " DECKTOWER V.079"

;; 0 = map screen, 1 = combat screen. Space on the map switches to combat
;; (TEMP: always the same placeholder fight — no map->combat wiring per node
;; yet, see CLAUDE.md's "what's not built"). Debounced separately from both
;; screens' own key handling since it's app.s that owns the transition.
_app_state:        .db 0
_app_space_locked:  .db 0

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

   call game_combat_init

   call game_map_init
   call game_app_draw_version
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
   ld a, (_app_state)
   or a
   jr nz, gau_combat

   call game_map_update
   call game_app_draw_version       ;; map screen only, per user direction —
                                     ;; the version marker doesn't need to
                                     ;; follow onto the combat screen too

   ld hl, #Key_Space
   call cpct_isKeyPressed_asm
   or a
   jr z, gau_space_unlock
   ld a, (_app_space_locked)
   or a
   jr nz, gau_common            ;; still held from the last press, ignore
   ld a, #1
   ld (_app_space_locked), a
   ld (_app_state), a
   call sys_render_clear_front_buffer
   call game_combat_draw_actors
   call game_combat_render_hand
   call game_combat_draw_desc
   call game_combat_draw_piles
   call game_combat_draw_intention
   call game_combat_draw_hud
   call game_combat_draw_endturn_hint
   jr gau_common
gau_space_unlock:
   xor a
   ld (_app_space_locked), a
   jr gau_common
gau_combat:
   ld a, (combat_over)
   or a
   jr nz, gau_combat_over
   call game_combat_hand_update    ;; HUD stays visible on screen, but only
                                    ;; redraws when a play actually changes it
                                    ;; (game_combat_play_selected) — redrawing
                                    ;; every frame regardless flickered
   jr gau_common
gau_combat_over:
   call cpct_isAnyKeyPressed_asm   ;; VICTORY/DEFEATED is on screen — any key
   jr z, gau_common                ;; returns to the map, per user direction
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

   ld a, (ec_state+ec_life)
   or a
   jr nz, gau_defeat                ;; enemy still alive: player lost
   call game_map_confirm_move       ;; won: step onto the node just fought...
   call game_map_mark_visited       ;; ...and mark it visited (footprint icon)
   xor a
   ld (_app_state), a
   call game_combat_init
   call sys_render_clear_front_buffer
   call game_map_render_all
   jr gau_common
gau_defeat:
   xor a
   ld (_app_state), a
   call game_combat_init
   call game_map_init                ;; run over on defeat: fresh map + cursor,
                                      ;; not just back to wherever you were
                                      ;; (user-reported bug — old code always
                                      ;; kept the current map on any return).
                                      ;; game_map_init ends in game_map_render_all,
                                      ;; which already clears+redraws the screen
   jr gau_common
gau_common:
   call cpct_waitVSYNC_asm
   ret

;;-----------------------------------------------------------------
;;
;; game_app_draw_version
;;
;;  Redraws the version string every frame — game_map_render_all clears the
;;  whole front buffer on every cursor move, which would otherwise erase it.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_app_draw_version:
   ld b, #2                        ;; y px, near the top of the screen
   ld c, #0                        ;; x bytes
   ld de, #0xC000
   call cpct_getScreenPtr_asm      ;; hl = addr
   ex de, hl                       ;; de = video address (sys_text_draw_string wants it in de)
   ld hl, #_game_version_string
   ld c, #0                        ;; colour index into _swapColors (0 = bright white slot)
   call sys_text_draw_string
   ret
