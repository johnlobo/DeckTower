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

.module game_potions_data

.include "cpctelera.h.s"
.include "game/potions_data.h.s"
.include "globals.inc"

.area _DATA

gc_potion_name::
    .dw gc_pn_0, gc_pn_1, gc_pn_2, gc_pn_3
    .dw gc_pn_4, gc_pn_5, gc_pn_6, gc_pn_7

gc_pn_0: .asciz "TONICO ROJO"
gc_pn_1: .asciz "FRASCO DE FUERZA"
gc_pn_2: .asciz "FRASCO DE FIRMEZA"
gc_pn_3: .asciz "ELIXIR DE FURIA"
gc_pn_4: .asciz "EXTRACTO VENENOSO"
gc_pn_5: .asciz "ALIENTO DE NIEBLA"
gc_pn_6: .asciz "BALSAMO DE PIEDRA"
gc_pn_7: .asciz "CANTIMPLORA"

;; 1 = usable outside combat (game/inventory.s's overlay). Only Cantimplora.
gc_potion_out_of_combat::
    .db 0, 0, 0, 0, 0, 0, 0, 1

gc_potion_bytecode::
    .dw gc_pbc_0, gc_pbc_1, gc_pbc_2, gc_pbc_3
    .dw gc_pbc_4, gc_pbc_5, gc_pbc_6, gc_pbc_7

gc_pbc_0: .db OP_HEAL, 8, OP_END                                    ;; Tonico Rojo
gc_pbc_1: .db OP_APPLY_STATUS_SELF, STATUS_STR, 2, OP_END           ;; Frasco de Fuerza
gc_pbc_2: .db OP_APPLY_STATUS_SELF, STATUS_DEX, 2, OP_END           ;; Frasco de Firmeza
gc_pbc_3: .db OP_GAIN_ENERGY, 2, OP_END                             ;; Elixir de Furia
gc_pbc_4: .db OP_APPLY_STATUS, STATUS_POISON, 6, OP_END             ;; Extracto Venenoso (needs a target)
gc_pbc_5: .db OP_DRAW, 3, OP_END                                    ;; Aliento de Niebla
gc_pbc_6: .db OP_BLOCK, 12, OP_END                                  ;; Balsamo de Piedra
gc_pbc_7: .db OP_HEAL, 15, OP_END                                   ;; Cantimplora
