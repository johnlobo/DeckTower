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
;;  sys/compression.h.s — shared ZX7B decrunch scratch buffer for menu-icon
;;  sprites stored compressed (see game/rest.s's HEAL/UPGRADE icons and
;;  game/market.h.s's LEAVE/REMOVE CARD icons — reward.s's SKIP icon reuses
;;  market's, same as the uncompressed original).
;;
;;  Sprites drawn via cpct_drawSprite_asm need a plain row-major byte buffer
;;  to blit FROM — the CPC screen itself can't be the decrunch destination
;;  for a sprite-sized sub-rectangle (a W x H icon's on-screen footprint is
;;  not a contiguous run of addresses: every 8 scanlines jumps +0x800, every
;;  full row jumps +80 — cpct_zx7b_decrunch_s's LDDR-based decompression can
;;  only write backwards through CONSECUTIVE addresses). Decrunching direct
;;  to video memory only works for a full linear screen dump (0xC000-0xFFFF,
;;  contiguous in address terms even though visually scanline-scrambled) —
;;  not applicable here. So: decrunch into _ZX7_SCRATCH (a plain RAM buffer,
;;  same row-major layout the uncompressed sprite arrays already used), then
;;  cpct_drawSprite_asm from there exactly as before.
;;
;;  _ZX7_SCRATCH is pinned at 0xB000 (cfg/build_config.mk's
;;  -Wl-b_ZX7_BUF=0xB000) — immediately above sys/messages.s's _MSG_BUF
;;  (0xAC00-0xAFFF), which sits at the first byte past the AMSDOS reserved
;;  block 0xA700-0xABFF. Both buffers are runtime-only scratch (never hold
;;  meaningful data at load time), so hex2bin emitting nothing for them is
;;  fine — same reasoning as _MSG_BUF's own comment. Together they span
;;  0xAC00-0xB28F. See build_config.mk for the 0xAC00-retry caveat
;;  (commit 132c979) — needs emulator re-verification.
;;==============================================================================
