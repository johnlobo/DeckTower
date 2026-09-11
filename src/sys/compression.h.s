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
;;  sys/compression.h.s — sprite-pack ZX7B unpacking into the shared
;;  _scratch_buf @ 0xAC00 (see cfg/build_config.mk for placement + sharing).
;;
;;  Packs (cfg/compression.mk ADD2PACK + PACKZX7B, from the .bin files
;;  cfg/image_conversion.mk emits with SET_OUTPUT bin):
;;    market_pack  = market.png frames 0,1 (LEAVE / REMOVE CARD; reward.s also
;;                   unpacks it and draws frame 0 for its SKIP icon)
;;    rest_pack    = rest.png   frames 0,1 (HEAL / UPGRADE)
;;
;;  Enemy sprites are NOT ZX7B-compressed: enemies.bin ships raw on disc,
;;  seeded whole into extra-RAM bank 1 at boot (sys/loader.s), and
;;  combat.s's gc_unpack_enemy plain-copies one 320-byte frame at a time
;;  into its OWN _ENEMY_BUF (0xB120) via sys_mem_copy_from_bank — no
;;  decompression, and no use of sys_compression_unpack below.
;;
;;  Why a RAM buffer at all: cpct_drawSprite_asm blits FROM a plain row-major
;;  byte buffer; the CPC screen can't be the decrunch destination for a
;;  sprite sub-rectangle (its on-screen footprint isn't a contiguous address
;;  run — +0x800 every 8 scanlines, +80 every row — and cpct_zx7b_decrunch_s
;;  only writes backwards through CONSECUTIVE addresses). So each menu screen
;;  unpacks its whole 2-frame pack into _scratch_buf, then draws each frame
;;  from _scratch_buf + <frame offset>.
;;
;;  _scratch_buf (0xAC00, SCRATCH_BUF_SIZE=1312) is also sys/messages.s's
;;  banner background-capture buffer — the two uses are never concurrent
;;  (menu screens vs combat). Runtime-only scratch above the AMSDOS load
;;  image, so hex2bin emits nothing for it. Emulator-verified from V.201.
;;==============================================================================
