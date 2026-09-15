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
;;  game/debug.h.s -- compile-time debug jump. Skips the normal map-
;;  navigation flow and boots straight into a specific screen with a
;;  specific gold/life/deck/enemy, entirely for manual and emulator-driven
;;  testing (see this project's CLAUDE.md).
;;
;;  HOW TO USE:
;;    1. Set DEBUG_ENABLED = 1 below.
;;    2. Set DEBUG_TARGET to the screen you want (DEBUG_TARGET_* below).
;;    3. Fill in DEBUG_GOLD/DEBUG_LIFE/DEBUG_MAX_LIFE and the DEBUG_DECK_*
;;       slots (up to DEBUG_DECK_COUNT of them) to whatever state you want
;;       the run to start in.
;;    4. If DEBUG_TARGET is a combat node, also set DEBUG_ENEMY_ID (and,
;;       for a two-enemy fight, DEBUG_ENEMY_PAIR=1 + DEBUG_ENEMY_ID_2).
;;    5. make clean && make && ./code-server-compile.sh -- the plain
;;       "make" alone is NOT enough: this file is a header, and the build
;;       does not track header edits as a reason to recompile the .s
;;       files that .include it, so a change here silently keeps using
;;       stale object files (confirmed: toggling DEBUG_ENABLED without
;;       "make clean" first produces ASlink "Undefined Global" errors
;;       for game_debug_apply/game_debug_force_enemy, or silently keeps
;;       running the OLD setting) until a clean rebuild picks it up.
;;    6. Set DEBUG_ENABLED back to 0 before shipping/committing a build
;;       meant to be played normally -- see "zero footprint" below. Then
;;       make clean && make again, same reason as step 5.
;;
;;  WHEN DISABLED (DEBUG_ENABLED=0, the default): game/debug.s's entire
;;  body, and game/combat.s's game_debug_force_enemy, are wrapped in
;;  ".if DEBUG_ENABLED ... .endif" -- the assembler emits nothing for
;;  either, so the disabled build carries zero extra bytes and behaves
;;  exactly like a build from before this feature existed. app.s's own
;;  call to game_debug_apply is wrapped the same way, so it doesn't even
;;  reference the (nonexistent) symbol when disabled.
;;
;;  WHAT IT DOES NOT DO: no in-game menu, no runtime toggle, no way to
;;  change these values without recompiling. That's deliberate -- see the
;;  brainstorming session that designed this (docs/superpowers/ if this
;;  project starts keeping specs) for why a menu was considered and
;;  dropped as unnecessary complexity for what this is actually for.
;;==============================================================================

.include "game/map.h.s"   ;; NODE_* constants, for DEBUG_TARGET below — this
                           ;; header gets assembled standalone too (build's
                           ;; auto .h.s compile step), so it must resolve
                           ;; NODE_COMBAT etc on its own, not just rely on
                           ;; whatever else happens to .include it first

DEBUG_ENABLED = 0    ;; 1 = compile the debug jump in. ALWAYS 0 on a commit
                      ;; meant to be playtested normally by someone who
                      ;; isn't debugging a specific screen/scenario.

;; Screen to jump to. One of game/map.h.s's NODE_* constants (NODE_COMBAT/
;; NODE_ELITE/NODE_BOSS/NODE_MARKET/NODE_REST/NODE_EVENT/NODE_CHEST), or
;; DEBUG_TARGET_MAP to just stay on the map (useful for testing map-only
;; changes with a specific gold/deck already set, without touching the
;; normal new-run defaults).
DEBUG_TARGET_MAP = 0xFF
DEBUG_TARGET = DEBUG_TARGET_MAP

DEBUG_GOLD     = 100
DEBUG_LIFE     = 50
DEBUG_MAX_LIFE = 50

;; Deck the run starts with instead of the normal 8-card starter (Slash
;; x4/id0, Guard x3/id1, Charge x1/id2 -- game/run.s). Card ids from
;; game/cards_data.s's real catalog (0-27). Only the first DEBUG_DECK_COUNT
;; of the 8 DEBUG_DECK_n slots below are actually copied -- the rest are
;; ignored, so you don't need to fill in all 8 for a smaller test deck.
DEBUG_DECK_COUNT = 3
DEBUG_DECK_0 = 0     ;; Slash
DEBUG_DECK_1 = 1     ;; Guard
DEBUG_DECK_2 = 2     ;; Charge
DEBUG_DECK_3 = 0
DEBUG_DECK_4 = 0
DEBUG_DECK_5 = 0
DEBUG_DECK_6 = 0
DEBUG_DECK_7 = 0

;; Enemy to force, when DEBUG_TARGET is a combat node -- overrides
;; whatever game_combat_init's own random selection would have picked, so
;; you can reliably test one specific enemy's behaviour. Id from game/
;; enemies_data.s's Level 1 roster (0-4 normal, 5-6 elite, 7 boss -- ids
;; 0-7 cover the same array regardless of DEBUG_TARGET's node type, so any
;; id works no matter which node type you jumped in as).
DEBUG_ENEMY_ID = 0

;; Set to 1 to force a TWO-enemy fight (DEBUG_ENEMY_ID at slot 0,
;; DEBUG_ENEMY_ID_2 at slot 1) instead of the single-enemy default --
;; lets you test pair-specific combat.s paths (gc_draw_pair_third_badge,
;; ENEMY_PAIR_X0/X1, ...) deterministically instead of relying on the
;; normal 50/50 coin flip (game_combat_init's own comment, game/combat.s).
DEBUG_ENEMY_PAIR = 0
DEBUG_ENEMY_ID_2 = 1
