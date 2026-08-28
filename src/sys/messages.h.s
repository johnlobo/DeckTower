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
;;  sys/messages.h.s — small centred banner window (ported from model01's
;;  src/sys/messages.s, trimmed down: no dynamic PRESS ANY KEY line, no
;;  auto-dismiss-with-delay mode, no elaborate geometry validation — this
;;  project's callers are a handful of known short strings, not arbitrary
;;  caller-supplied text, so the defensive bounds-checking model01 needs
;;  isn't earning its keep here).
;;
;;  sys_messages_init
;;    Zeroes the _msg_buffer scratch area. Call once at startup before
;;    any show/close. Required because the buffer is placed at 0xAC00,
;;    above the continuous AMSDOS load image, so the loader does not
;;    initialise it.
;;
;;  sys_messages_show
;;  on game/ (see workspace CLAUDE.md), but the caller may need to pump a
;;  game-owned animation tick (game/combat.s's gc_hit_anim_tick) while
;;  holding a banner on screen, which only game/combat.s knows how to do.
;;  Call sys_messages_close afterward to restore whatever was behind it.
;;
;;  IMPORTANT — buffer placement: the background-capture buffer is fixed
;;  at 0xAC00, above the continuous AMSDOS load image.  It cannot live at
;;  0x0300 because that range is now used by DeckTower's own code (see
;;  cfg/build_config.mk's memory-map notes).  model01's equivalent
;;  (message_buffer) sat at 0x0300, which was safe there only because
;;  model01's code started at 0x4000.
;;
;;  The area is declared REL in assembly and pinned at 0xAC00 by the
;;  linker flag -Wl-b_MSG_BUF=0xAC00.  Because the address is above the
;;  load image, hex2bin does not emit initialised contents; the caller
;;  must invoke sys_messages_init() at startup to zero the 1024-byte
;;  scratch area before the first banner.
;;==============================================================================

MSG_BUFFER_ADDR = 0xAC00
MSG_BUFFER_SIZE = 1024

MSG_H = 20        ;; px, box height (one text line + border/padding)
MSG_Y = 85        ;; px, box top — centred across the actor/HUD boundary
MSG_BORDER_PEN = 15  ;; white
MSG_FILL_PEN   = 2   ;; bright blue (was black — user direction)
