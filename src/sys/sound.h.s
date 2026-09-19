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
;;  sys/sound.h.s — Arkos Tracker 3 AKG sound engine interface. Copied
;;  verbatim from boop (src/audio/BoopAudioAT3.s, same player + the same 4
;;  boop subsongs/SFX — boop's own music, per user direction, not new
;;  DeckTower-authored songs) — no AT3/RASM/Disark toolchain available in
;;  this environment to regenerate/re-export anything, so this file and
;;  BoopAudioAT3.s are the reusable unit as-is.
;;
;;  Subsong mapping differs from boop's (DeckTower has different screens):
;;   SUBSONG_MENU  (0) — main menu, MAZO/AYUDA sub-screens
;;   SUBSONG_GAME  (1) — map/combat/market/rest/event/chest (everything
;;                       during a run)
;;   SUBSONG_WIN   (2) — reward screen (after winning a fight)
;;   SUBSONG_LOSE  (3) — defeat (back at the main menu after a loss)
;;==============================================================================

;; Arkos Tracker 3 AKG symbols (defined in src/audio/BoopAudioAT3.s) and
;; this header's own public symbols are declared once, centrally, in
;; src/globals.inc — not redeclared here (project convention).

;;
;; Subsong indices (must match the AT3 BoopAkg export order)
;;
SUBSONG_MENU = 0
SUBSONG_GAME = 1
SUBSONG_WIN  = 2
SUBSONG_LOSE = 3

;;
;; AY channel indices for PLY_AKG_PLAYSOUNDEFFECT
;;
SND_CH_A = 0
SND_CH_B = 1
SND_CH_C = 2

;; WIN/LOSE are one-shot stingers, not loops — AT3 loops any subsong back
;; to its own loop point by default (boop's own match.s relies on this
;; same fixed-frame cutoff for the exact same reason: nothing in the
;; subsong data itself marks "don't loop"). sys_sound_tick (sound.s) counts
;; this many interrupt frames after sys_sound_start_win_music/lose_music,
;; then calls sys_sound_stop — same value boop uses for the same songs
;; (~3s at 50Hz).
SND_ONESHOT_FRAMES = 150
