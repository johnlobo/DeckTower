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
;;  sys/bytecode.h.s — combat effect interpreter (cards + enemy turns)
;;
;;  Single opcode set, per TECH.md "Motor de efectos de carta". A card's effect
;;  and an enemy's turn are both just a byte sequence terminated by OP_END,
;;  run by sys_bytecode_run with IX=self, IY=target.
;;
;;  Both the player-in-combat struct and each enemy-in-combat struct share the
;;  SAME leading field layout (see BeginStruct cbt below) so the interpreter
;;  can read/write life/block/status through IX or IY without caring whether
;;  it points at the player or an enemy. Fields specific to one side (player
;;  energy, enemy turn pointer/id) live immediately after the common prefix —
;;  see PC_ENERGY_OFFSET below — and are only touched by opcodes that only
;;  make sense for that side (OP_DRAW / OP_GAIN_ENERGY are player-only by
;;  construction: only ever present in card bytecode, never in an enemy turn).
;;
;;  No generic block/loop nesting (no OP_REPEAT / OP_IF wrapping an arbitrary
;;  next opcode) — every multi-hit or conditional card in design/cards.md only
;;  ever wraps a single OP_DAMAGE, so OP_DAMAGE_REPEAT and OP_DAMAGE_IF_STATUS
;;  cover the real catalog without needing runtime opcode-length parsing.
;;==============================================================================

.include "sys/struct.inc"

;;------------------------------------------------------------------------------
;; Common combat entity struct — shared prefix of the player and enemy structs
;;------------------------------------------------------------------------------
BeginStruct cbt
Field cbt, life          , 1
Field cbt, max_life       , 1
Field cbt, block          , 1
Field cbt, status_poison  , 1
Field cbt, status_weak    , 1
Field cbt, status_vuln    , 1
Field cbt, status_str     , 1
Field cbt, status_dex     , 1
EndStruct cbt

;; Player-only fields, appended right after the cbt prefix in the player's
;; combat struct (see TECH.md's `pc` struct — must keep this layout).
PC_ENERGY_OFFSET     = sizeof_cbt
PC_ENERGY_MAX_OFFSET = sizeof_cbt + 1

;;------------------------------------------------------------------------------
;; Status type ids, used as the operand of OP_APPLY_STATUS*
;;------------------------------------------------------------------------------
STATUS_POISON = 0
STATUS_WEAK   = 1
STATUS_VULN   = 2
STATUS_STR    = 3
STATUS_DEX    = 4

;;------------------------------------------------------------------------------
;; Opcodes — each has a fixed, statically-known operand length
;;------------------------------------------------------------------------------
OP_END                  = 0    ;; .db OP_END
OP_DAMAGE                = 1    ;; .db OP_DAMAGE, value                 (to target)
OP_DAMAGE_ALL             = 2    ;; .db OP_DAMAGE_ALL, value              (to all enemies — this interpreter still only ever sees one IY per run, so hitting all of them is the CALLER's job: game/combat.s's game_combat_play_selected special-cases this opcode and re-runs the whole bytecode once per alive ec_state slot, see gcps_target_all)
OP_BLOCK                 = 3    ;; .db OP_BLOCK, value                  (self)
OP_APPLY_STATUS           = 4    ;; .db OP_APPLY_STATUS, type, value      (to target)
OP_APPLY_STATUS_ALL       = 5    ;; .db OP_APPLY_STATUS_ALL, type, value  (TODO: still a single-target stub — game_combat_play_selected doesn't special-case this one yet, only OP_DAMAGE_ALL)
OP_APPLY_STATUS_SELF      = 6    ;; .db OP_APPLY_STATUS_SELF, type, value (self)
OP_DRAW                  = 7    ;; .db OP_DRAW, n                        (player-only)
OP_GAIN_ENERGY            = 8    ;; .db OP_GAIN_ENERGY, n                  (player-only)
OP_LOSE_LIFE               = 9    ;; .db OP_LOSE_LIFE, n                     (self, ignores block)
OP_HEAL_SELF_BY_DAMAGE      = 10   ;; .db OP_HEAL_SELF_BY_DAMAGE                (self += sys_bytecode_last_damage, capped at max_life)
OP_DAMAGE_REPEAT          = 11   ;; .db OP_DAMAGE_REPEAT, value, count     (to target, `count` separate hits — Golpe Gemelo, Ráfaga...)
OP_DAMAGE_IF_STATUS        = 12   ;; .db OP_DAMAGE_IF_STATUS, value, type    (extra damage instance to target, only if target already has that status — Tajo Preciso)
OP_EXHAUST                = 13   ;; .db OP_EXHAUST                          (card goes to the exhausted zone instead of discard)
OP_STEAL_GOLD             = 14   ;; .db OP_STEAL_GOLD, value   (enemy-only — steals `value` gold from the player's run. A pure structural no-op HERE: run_gold is game/run.s state, which sys/ must never touch — this just skips its operand. game/combat.s's gc_run_one_enemy_turn peeks for this opcode BEFORE running the step and applies the actual gold loss itself after sys_bytecode_run returns, same pattern as its OP_DAMAGE hit-flash peek)
OP_HEAL                   = 15   ;; .db OP_HEAL, value   (self += value, capped at cbt_max_life — flat heal, unlike OP_HEAL_SELF_BY_DAMAGE which heals by whatever the LAST damage op dealt. Added for game/potions_data.s's Tónico Rojo/Cantimplora — no card in the catalog needs a flat self-heal, but nothing stops one using it later)

SYS_BYTECODE_MAX_OPS = 32  ;; safety valve, same idea as sys/beh.s's per-tick budget

;;------------------------------------------------------------------------------
;; Public variables
;;------------------------------------------------------------------------------
;; sys_bytecode_last_damage    — life lost by the target on the last damage op,
;;   after block mitigation. Consumed by OP_HEAL_SELF_BY_DAMAGE.
;; sys_bytecode_exhaust        — set to 1 by OP_EXHAUST, left at 0 otherwise.
;;   game/combat.s (not built yet) reads this after sys_bytecode_run returns
;;   to decide discard vs exhaust.
;; sys_bytecode_pending_draw   — accumulates OP_DRAW operands; game/combat.s
;;   (not built yet) will consume and clear it once the deck/hand arrays exist.

;;------------------------------------------------------------------------------
;; Public routines
;;------------------------------------------------------------------------------
;; sys_bytecode_run
;;   Input:  HL = bytecode address, IX = self, IY = target
;;   Output: sys_bytecode_last_damage / sys_bytecode_exhaust / sys_bytecode_pending_draw updated as above
;;   Modified: AF, BC, DE, HL
