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

.module bytecode_system

.include "sys/bytecode.h.s"
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

sys_bytecode_last_damage::  .db 0
sys_bytecode_exhaust::      .db 0
sys_bytecode_pending_draw:: .db 0

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; sys_bytecode_run
;;
;;  Runs a bytecode sequence until OP_END or the per-run safety budget.
;;  Input:  HL = bytecode address, IX = self, IY = target
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
sys_bytecode_run::
    xor a
    ld (sys_bytecode_exhaust), a
    ld b, #SYS_BYTECODE_MAX_OPS
sbr_loop:
    ld a, b
    or a
    ret z                        ;; budget exhausted: stop safely
    dec b
    call sys_bytecode_step
    jr nc, sbr_loop
    ret                          ;; OP_END reached

;;-----------------------------------------------------------------
;;
;; sys_bytecode_step
;;
;;  Executes exactly one opcode at (HL) and advances HL past it.
;;  Input:  HL = bytecode cursor, IX = self, IY = target
;;  Output: carry set if the opcode was OP_END (or unrecognised)
;;  Modified: AF, BC, DE, HL
;;
sys_bytecode_step::
    ld a, (hl)
    inc hl
    or a
    jr z, sbs_is_end
    cp #OP_DAMAGE
    jp z, sbs_damage
    cp #OP_DAMAGE_ALL
    jp z, sbs_damage              ;; TODO: single-target stub, see sys/bytecode.h.s
    cp #OP_BLOCK
    jp z, sbs_block
    cp #OP_APPLY_STATUS
    jp z, sbs_status_target
    cp #OP_APPLY_STATUS_ALL
    jp z, sbs_status_target       ;; TODO: single-target stub, see sys/bytecode.h.s
    cp #OP_APPLY_STATUS_SELF
    jp z, sbs_status_self
    cp #OP_DRAW
    jp z, sbs_draw
    cp #OP_GAIN_ENERGY
    jp z, sbs_energy
    cp #OP_LOSE_LIFE
    jp z, sbs_lose_life
    cp #OP_HEAL_SELF_BY_DAMAGE
    jp z, sbs_heal
    cp #OP_DAMAGE_REPEAT
    jp z, sbs_damage_repeat
    cp #OP_DAMAGE_IF_STATUS
    jp z, sbs_damage_if_status
    cp #OP_EXHAUST
    jp z, sbs_exhaust
    cp #OP_STEAL_GOLD
    jp z, sbs_steal_gold
    cp #OP_HEAL
    jp z, sbs_heal_value
sbs_is_end:
    scf
    ret

;;-----------------------------------------------------------------
;; sbc_apply_damage
;;   Input:  A = base damage value, IX = self (source of Fuerza), IY = target
;;   Output: target's block/life updated, sys_bytecode_last_damage set
;;   Modified: AF, BC, DE
sbc_apply_damage:
    add a, cbt_status_str(ix)
    ld b, a                        ;; b = total after Fuerza

    ld a, cbt_status_weak(ix)      ;; Debilidad (-daño infligido, DESIGN.md)
    or a                            ;; is the ATTACKER's own weak, not the
    jr z, sbc_w_done                ;; target's — was checking (iy), backwards
    ld a, b
    srl a
    srl a                          ;; a = total/4
    ld c, a
    ld a, b
    sub c
    ld b, a                        ;; total -= total/4 (Debilidad)
sbc_w_done:
    ld a, cbt_status_vuln(iy)
    or a
    jr z, sbc_v_done
    ld a, b
    srl a                          ;; a = total/2
    ld c, a
    ld a, b
    add a, c
    ld b, a                        ;; total += total/2 (Vulnerable)
sbc_v_done:
    ;; b = final incoming damage. apply to target block then life.
    ld a, cbt_block(iy)
    or a
    jr z, sbc_noblock
    cp b
    jr c, sbc_block_partial        ;; block < damage
    sub b
    ld cbt_block(iy), a            ;; block absorbs it all
    ld c, #0
    jr sbc_life
sbc_block_partial:
    ld d, a                        ;; d = old block
    xor a
    ld cbt_block(iy), a            ;; block -> 0
    ld a, b
    sub d
    ld c, a                        ;; c = dealt = damage - old block
    jr sbc_life
sbc_noblock:
    ld c, b                        ;; dealt = full damage
sbc_life:
    ld a, cbt_life(iy)
    cp c
    jr nc, sbc_life_ok
    xor a
    ld cbt_life(iy), a
    jr sbc_store
sbc_life_ok:
    sub c
    ld cbt_life(iy), a
sbc_store:
    ld a, c
    ld (sys_bytecode_last_damage), a
    ret

sbs_damage:
    ld a, (hl)
    inc hl
    call sbc_apply_damage
    or a
    ret

sbs_block:
    ld a, (hl)
    inc hl
    add a, cbt_status_dex(ix)
    ld c, a
    ld a, cbt_block(ix)
    add a, c
    ld cbt_block(ix), a
    or a
    ret

sbs_status_target:
    ld a, (hl)
    inc hl
    ld c, a                       ;; c = type
    ld a, (hl)
    inc hl                        ;; a = value
    ld d, a
    push hl                       ;; save bytecode cursor
    push iy
    pop hl                        ;; hl = target base
    ld a, l
    add a, #cbt_status_poison
    add a, c
    ld l, a
    ld a, h
    adc a, #0
    ld h, a
    ld a, (hl)
    add a, d
    jr nc, sbst_t_nc
    ld a, #255
sbst_t_nc:
    ld (hl), a
    pop hl                        ;; restore bytecode cursor
    or a
    ret

sbs_status_self:
    ld a, (hl)
    inc hl
    ld c, a                       ;; c = type
    ld a, (hl)
    inc hl                        ;; a = value
    ld d, a
    push hl                       ;; save bytecode cursor
    push ix
    pop hl                        ;; hl = self base
    ld a, l
    add a, #cbt_status_poison
    add a, c
    ld l, a
    ld a, h
    adc a, #0
    ld h, a
    ld a, (hl)
    add a, d
    jr nc, sbst_s_nc
    ld a, #255
sbst_s_nc:
    ld (hl), a
    pop hl                        ;; restore bytecode cursor
    or a
    ret

sbs_draw:
    ld a, (hl)
    inc hl
    ld c, a
    ld a, (sys_bytecode_pending_draw)
    add a, c
    ld (sys_bytecode_pending_draw), a
    or a
    ret

sbs_energy:
    ld a, (hl)
    inc hl
    ld c, a
    ld a, PC_ENERGY_OFFSET(ix)
    add a, c
    ld PC_ENERGY_OFFSET(ix), a
    or a
    ret

sbs_lose_life:
    ld a, (hl)
    inc hl
    ld c, a
    ld a, cbt_life(ix)
    cp c
    jr nc, sbll_ok
    xor a
    ld cbt_life(ix), a
    or a
    ret
sbll_ok:
    sub c
    ld cbt_life(ix), a
    or a
    ret

sbs_heal:
    ld a, (sys_bytecode_last_damage)
    ld c, a
    ld a, cbt_life(ix)
    add a, c
    ld d, a                       ;; d = candidate new life
    ld a, cbt_max_life(ix)
    cp d
    jr nc, sbh_ok                 ;; max_life >= candidate: keep candidate
    ld d, a                       ;; clamp to max_life
sbh_ok:
    ld a, d
    ld cbt_life(ix), a
    or a
    ret

sbs_heal_value:
    ld a, (hl)
    inc hl
    ld c, a                       ;; c = value
    ld a, cbt_life(ix)
    add a, c
    ld d, a                       ;; d = candidate new life
    ld a, cbt_max_life(ix)
    cp d
    jr nc, sbhv_ok                ;; max_life >= candidate: keep candidate
    ld d, a                       ;; clamp to max_life
sbhv_ok:
    ld a, d
    ld cbt_life(ix), a
    or a
    ret

sbs_damage_repeat:
    ld a, (hl)
    inc hl
    ld e, a                       ;; e = base damage value
    ld a, (hl)
    inc hl
    ld d, a                       ;; d = remaining hits
sbdr_loop:
    ld a, d
    or a
    jr z, sbdr_done
    dec d
    push de
    ld a, e
    call sbc_apply_damage
    pop de
    jr sbdr_loop
sbdr_done:
    or a
    ret

sbs_damage_if_status:
    ld a, (hl)
    inc hl
    ld e, a                       ;; e = bonus damage value
    ld a, (hl)
    inc hl
    ld c, a                       ;; c = status type
    push hl                       ;; save bytecode cursor
    push iy
    pop hl
    ld a, l
    add a, #cbt_status_poison
    add a, c
    ld l, a
    ld a, h
    adc a, #0
    ld h, a
    ld a, (hl)
    or a
    jr z, sbdis_skip
    ld a, e
    call sbc_apply_damage
sbdis_skip:
    pop hl                        ;; restore bytecode cursor
    or a
    ret

sbs_steal_gold:
    inc hl                         ;; skip the value operand — sys/ must not
    or a                           ;; touch game/run.s's run_gold, see
    ret                            ;; sys/bytecode.h.s's doc comment

sbs_exhaust:
    ld a, #1
    ld (sys_bytecode_exhaust), a
    or a
    ret
