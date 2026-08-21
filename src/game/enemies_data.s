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

.module game_enemies_data

.include "cpctelera.h.s"
.include "game/enemies_data.h.s"
.include "game/combat.h.s"        ;; OP_*/STATUS_* (via sys/bytecode.h.s)
.include "globals.inc"

;;
;; Start of _DATA area
;;

.area _DATA

;; Level 1 roster — design/enemies.md's exact numbers. Ids 0-4 normal,
;; 5-6 elite, 7 boss (see enemies_data.h.s's ENEMY_L1_* ranges).
gc_enemy_life:: .db 8, 14, 10, 12, 16, 35, 42, 80
;;              Rata  Esbirro  Murc  Saq  Limo  Verd  Golem  Carc

gc_enemy_pattern_len:: .db 1, 3, 1, 3, 2, 3, 2, 3

gc_enemy_pattern_table::
    .dw gc_pattern_rata,    gc_pattern_esbirro, gc_pattern_murcielago, gc_pattern_saqueador
    .dw gc_pattern_limo,    gc_pattern_verdugo, gc_pattern_golem,      gc_pattern_carcelero

;; 0 — Rata Chirriante: Ataca 4 cada turno
gc_pattern_rata:
    .dw gc_ebc_atk4
gc_ebc_atk4: .db OP_DAMAGE, 4, OP_END

;; 1 — Esbirro Oxidado: Ataca 6 / Ataca 6 / Bloquea 5
gc_pattern_esbirro:
    .dw gc_ebc_atk6a, gc_ebc_atk6b, gc_ebc_block5
gc_ebc_atk6a:  .db OP_DAMAGE, 6, OP_END
gc_ebc_atk6b:  .db OP_DAMAGE, 6, OP_END
gc_ebc_block5: .db OP_BLOCK, 5, OP_END

;; 2 — Murcielago Espinoso: Ataca 3 + 2 Veneno cada turno
gc_pattern_murcielago:
    .dw gc_ebc_atk3poison
gc_ebc_atk3poison: .db OP_DAMAGE, 3, OP_APPLY_STATUS, STATUS_POISON, 2, OP_END

;; 3 — Saqueador: Ataca 5 / Roba oro (sin daño) / Ataca 5
;; "Roba oro" steals 5 gold from run_gold (game/combat.s's gc_run_one_enemy_
;; turn special-cases OP_STEAL_GOLD around sys_bytecode_run — see its own
;; comment; the opcode itself is a structural no-op inside sys/bytecode.s).
gc_pattern_saqueador:
    .dw gc_ebc_atk5a, gc_ebc_steal, gc_ebc_atk5b
gc_ebc_atk5a:  .db OP_DAMAGE, 5, OP_END
gc_ebc_steal:  .db OP_STEAL_GOLD, 5, OP_END
gc_ebc_atk5b:  .db OP_DAMAGE, 5, OP_END

;; 4 — Limo Acido: Bloquea 6 / Ataca 8
gc_pattern_limo:
    .dw gc_ebc_block6, gc_ebc_atk8
gc_ebc_block6: .db OP_BLOCK, 6, OP_END
gc_ebc_atk8:   .db OP_DAMAGE, 8, OP_END

;; 5 — Verdugo Novato (elite): Ataca 10 / Ataca 10 / Aplica 3 Debilidad
gc_pattern_verdugo:
    .dw gc_ebc_atk10a, gc_ebc_atk10b, gc_ebc_weak3
gc_ebc_atk10a: .db OP_DAMAGE, 10, OP_END
gc_ebc_atk10b: .db OP_DAMAGE, 10, OP_END
gc_ebc_weak3:  .db OP_APPLY_STATUS, STATUS_WEAK, 3, OP_END

;; 6 — Golem de Barro (elite): Bloquea 10 / Ataca 14
gc_pattern_golem:
    .dw gc_ebc_block10, gc_ebc_atk14
gc_ebc_block10: .db OP_BLOCK, 10, OP_END
gc_ebc_atk14:   .db OP_DAMAGE, 14, OP_END

;; 7 — El Carcelero (boss): Ataca 12 / Aplica 4 Vulnerable / Ataca 18
gc_pattern_carcelero:
    .dw gc_ebc_atk12, gc_ebc_vuln4, gc_ebc_atk18
gc_ebc_atk12:  .db OP_DAMAGE, 12, OP_END
gc_ebc_vuln4:  .db OP_APPLY_STATUS, STATUS_VULN, 4, OP_END
gc_ebc_atk18:  .db OP_DAMAGE, 18, OP_END
