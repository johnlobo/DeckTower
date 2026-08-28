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
;;  sys/compression.h.s — shared ZX7B unpack scratch for the two-icon menu
;;  screens whose sprites are stored compressed as packs:
;;    market_pack  = market.png frames 0,1 (LEAVE / REMOVE CARD icons; reward.s
;;                   also unpacks this pack and draws frame 0 for its SKIP icon)
;;    rest_pack    = rest.png   frames 0,1 (HEAL / UPGRADE icons)
;;  Both packs are built by cfg/compression.mk (ADD2PACK + PACKZX7B) from the
;;  <name>.bin files that cfg/image_conversion.mk now emits (SET_OUTPUT bin)
;;  instead of the old uncompressed C arrays.
;;
;;  Sprites drawn via cpct_drawSprite_asm need a plain row-major byte buffer to
;;  blit FROM — the CPC screen can't be the decrunch destination for a sprite-
;;  sized sub-rectangle (a W x H icon's on-screen footprint is not a contiguous
;;  run of addresses: every 8 scanlines jumps +0x800, every full row +80 — and
;;  cpct_zx7b_decrunch_s writes backwards through CONSECUTIVE addresses only).
;;  So each screen unpacks its whole pack once into _zx7_scratch (a plain RAM
;;  buffer, same row-major layout the uncompressed arrays used), then
;;  cpct_drawSprite_asm from _zx7_scratch + <frame offset>.
;;
;;  _zx7_scratch is pinned at 0xB000 (-Wl-b_ZX7_BUF=0xB000) — immediately above
;;  sys/messages.s's _MSG_BUF (0xAC00-0xAFFF), which sits at the first byte past
;;  the AMSDOS reserved block 0xA700-0xABFF. Both buffers are runtime-only
;;  scratch (never hold meaningful data at load time), so hex2bin emitting
;;  nothing for them is fine. Together they span 0xAC00-0xB28F+ (msg 1024B +
;;  scratch ZX7_SCRATCH_SIZE). See build_config.mk for the 0xAC00-retry caveat
;;  (commit 132c979) — emulator-verified from V.201.
;;==============================================================================
