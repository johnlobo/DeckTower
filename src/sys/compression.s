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

.module sys_compression

.include "cpctelera.h.s"
.include "config.h.s"
.include "globals.inc"

;;
;; _ZX7_SCRATCH — see compression.h.s for the full placement rationale.
;; Plain REL area (same trick as sys/messages.s's _MSG_BUF), pinned at
;; 0xB000 by -Wl-b_ZX7_BUF=0xB000 (cfg/build_config.mk) — immediately
;; above _MSG_BUF (0xAC00-0xAFFF).
;;
.area _ZX7_BUF
_zx7_scratch: .ds ZX7_SCRATCH_SIZE
_zx7_scratch_end:

.area _CODE

;;-----------------------------------------------------------------
;;
;; sys_compression_decrunch_sprite
;;
;;  Decrunches a ZX7B-compressed sprite into the shared _ZX7_SCRATCH
;;  buffer and returns a pointer to the start of the decompressed data,
;;  ready to feed straight into cpct_drawSprite_asm's HL (source) param.
;;  Input: HL = source_end (last byte of the compressed array)
;;         BC = decompressed size in bytes (the sprite's own W*H — the
;;              caller already knows this, same as it always has for the
;;              uncompressed array)
;;  Output: HL = pointer to the first byte of the decompressed sprite
;;  Modified: AF, BC, DE, HL
;;
sys_compression_decrunch_sprite::
    push bc
    ld de, #_zx7_scratch_end
    call cpct_zx7b_decrunch_s_asm
    pop bc
    ld hl, #_zx7_scratch_end
    and a
    sbc hl, bc
    inc hl
    ret
