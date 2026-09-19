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

.module sys_sound

.include "cpctelera.h.s"
.include "sys/sound.h.s"
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

_snd_music_active:: .db 0    ;; 1 = interrupt handler calls PLY_AKG_PLAY each frame
_snd_stop_countdown: .db 0   ;; 0 = loop forever (menu/game music); >0 = frames
                              ;; left before sys_sound_tick auto-stops (win/
                              ;; lose one-shot stingers), decremented once/frame

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; sys_sound_init
;;
;;  Initializes Arkos Tracker 3 AKG with the menu subsong and SFX table.
;;  Call once at boot (game/app.s's game_app_init). Music does NOT start
;;  playing yet — sys_sound_start_menu_music (called right after by
;;  game/menu.s) enables it.
;;
sys_sound_init::
    ld hl, #_START
    ld a, #SUBSONG_MENU
    call _PLY_AKG_INIT
    ld hl, #_BOOP_FXSOUNDEFFECTS
    call _PLY_AKG_INITSOUNDEFFECTS
    xor a
    ld (_snd_music_active), a
    ld (_snd_stop_countdown), a
    ret

;;-----------------------------------------------------------------
;; sys_sound_start_game_music
;;   (Re)initializes with the gameplay subsong and enables playback. Call
;;   entering the map/combat/market/rest/event/chest screens.
sys_sound_start_game_music::
    xor a
    ld (_snd_music_active), a   ;; prevent interrupt playback while AKG state is rebuilt
    ld (_snd_stop_countdown), a ;; loops forever — no auto-stop
    ld hl, #_START
    ld a, #SUBSONG_GAME
    call _PLY_AKG_INIT
    ld a, #1
    ld (_snd_music_active), a
    ret

;;-----------------------------------------------------------------
;; sys_sound_start_menu_music
;;   Switches to the menu subsong and enables playback. Call entering the
;;   main menu screen.
sys_sound_start_menu_music::
    xor a
    ld (_snd_music_active), a
    ld (_snd_stop_countdown), a ;; loops forever — no auto-stop
    ld hl, #_START
    ld a, #SUBSONG_MENU
    call _PLY_AKG_INIT
    ld a, #1
    ld (_snd_music_active), a
    ret

;;-----------------------------------------------------------------
;; sys_sound_start_win_music
;;   Starts the victory subsong. Call entering the reward screen.
sys_sound_start_win_music::
    xor a
    ld (_snd_music_active), a
    ld hl, #_START
    ld a, #SUBSONG_WIN
    call _PLY_AKG_INIT
    ld a, #1
    ld (_snd_music_active), a
    ld a, #SND_ONESHOT_FRAMES   ;; one-shot — sys_sound_tick auto-stops it
    ld (_snd_stop_countdown), a ;; after this many frames instead of looping
    ret

;;-----------------------------------------------------------------
;; sys_sound_start_lose_music
;;   Starts the defeat subsong. Call on a real defeat, before returning to
;;   the main menu.
sys_sound_start_lose_music::
    xor a
    ld (_snd_music_active), a
    ld hl, #_START
    ld a, #SUBSONG_LOSE
    call _PLY_AKG_INIT
    ld a, #1
    ld (_snd_music_active), a
    ld a, #SND_ONESHOT_FRAMES
    ld (_snd_stop_countdown), a
    ret

;;-----------------------------------------------------------------
;; sys_sound_stop
;;   Stops playback immediately.
sys_sound_stop::
    xor a
    ld (_snd_music_active), a
    ld (_snd_stop_countdown), a
    call _PLY_AKG_STOP
    ret

;;-----------------------------------------------------------------
;;
;; sys_sound_tick
;;
;;  Pumped once/frame from sys/system.s's int_handler5 (replaces a bare
;;  PLY_AKG_PLAY call there). Plays the current frame's music/SFX, then —
;;  only when _snd_stop_countdown is nonzero (set by sys_sound_start_win_
;;  music/lose_music, left at 0 by every other start_* — see their own
;;  comments) — decrements it and calls sys_sound_stop once it reaches 0,
;;  so the WIN/LOSE stingers play once and go silent instead of looping
;;  forever like AT3's default subsong behaviour (same fixed-frame cutoff
;;  boop's own match.s uses on these exact songs, WIN_MUSIC_FRAMES there).
;;  Modified: AF, BC, DE, HL (all via PLY_AKG_PLAY, but saved/restored
;;  around it since this runs inside an interrupt handler)
;;
sys_sound_tick::
    ld a, (_snd_music_active)
    or a
    ret z
    exx
    ex af', af
    push af
    push bc
    push de
    push hl
    call _PLY_AKG_PLAY
    pop hl
    pop de
    pop bc
    pop af
    ex af', af
    exx

    ld hl, #_snd_stop_countdown
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ret nz
    jp sys_sound_stop
