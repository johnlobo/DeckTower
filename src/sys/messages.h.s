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
;;  sys_messages_show draws the box + centred text and returns immediately
;;  — it does NOT hold/wait itself. That's deliberate: sys/ must not depend
;;  on game/ (see workspace CLAUDE.md), but the caller may need to pump a
;;  game-owned animation tick (game/combat.s's gc_hit_anim_tick) while
;;  holding a banner on screen, which only game/combat.s knows how to do.
;;  Call sys_messages_close afterward to restore whatever was behind it.
;;
;;  IMPORTANT — buffer placement: the background-capture buffer is fixed
;;  at MSG_BUFFER_ADDR, ABOVE 0x8000 (per user direction). model01's
;;  equivalent (message_buffer) sits at 0x0300, which was safe THERE
;;  because model01's code starts at Z80CODELOC=0x4000 — but DeckTower's
;;  own code now starts at 0x0300 (see cfg/build_config.mk's memory-map
;;  notes), so reusing 0x0300 here would silently corrupt live code. Never
;;  move this buffer without re-checking Z80CODELOC's current value.
;;==============================================================================

;; MSG_BUFFER_ADDR history: 0x8100 -> 0x8800 (2026-08-20, main _CODE/_DATA/
;; _CODE_BOOT grew to within 14 bytes of 0x8100) -> tried 0xAC00 (2026-08-24,
;; to stop spending budget below 0xA6FF on a buffer that doesn't need to be
;; there — reasoning was 0xA700-0xABFF is AMSDOS's disc workspace, dead
;; once our code is running, and default SP=0xC000 growing down leaves
;; headroom below it) -> REVERTED back to 0x8800 same day: user testing
;; confirmed 0xAC00 hangs the game for real (isolated via step-by-step
;; bisection of this whole session's changes — every OTHER change tested
;; clean, only this address move broke it). Whatever actually lives in
;; that region (this project's own reasoning about it was wrong somewhere
;; — possibly CPCtelera engine internals, not just raw AMSDOS/stack), don't
;; retry moving this above 0xA6FF without an emulator to verify it live.
MSG_BUFFER_ADDR = 0x8800
MSG_BUFFER_SIZE = 1024     ;; generous — actual boxes use well under this

MSG_H = 20        ;; px, box height (one text line + border/padding)
MSG_Y = 85        ;; px, box top — centred across the actor/HUD boundary
MSG_BORDER_PEN = 15  ;; white
MSG_FILL_PEN   = 2   ;; bright blue (was black — user direction)
