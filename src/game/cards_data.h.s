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
;;  game/cards_data.h.s — the real card catalog (design/cards.md's approved
;;  25-card pool + the 8-card starter deck), replacing combat.s's old 10-id
;;  TEMP test catalog. Ids 0-2 are the starter cards (Slash/Guard/Charge, same
;;  ids game/run.s's game_run_init_new already hardcodes); ids 3-27 are the
;;  25-card reward pool (14 common, 8 uncommon, 3 rare, in that id order) —
;;  see game/reward.h.s's REWARD_POOL_START/REWARD_POOL_SIZE, which only draw
;;  from this range so starter cards can't show up as a reward.
;;
;;  gc_card_desc/gc_card_cost/gc_card_bytecode/gc_card_desc_num_offset (all
;;  defined in cards_data.s) are consumed by game/combat.s exactly as the old
;;  TEMP arrays were — same shape, same id-indexed word tables — so combat.s
;;  itself needed no structural changes, only deletion of its own copy of
;;  this data.
;;==============================================================================

.include "sys/bytecode.h.s"

CARDS_COUNT = 28

;; Card upgrade (StS-style "+"): packed into the same id byte everywhere a
;; card id is stored (combat_deck/hand/discard/exhaust, run_deck) — the flag
;; MUST travel with the id through shuffles/draws/discards, so it can't be a
;; separate array indexed by position (see TECH.md-adjacent brainstorming,
;; 2026-08-21). Bit 7 is free: CARDS_COUNT=28 fits in 5 bits.
CARD_UPGRADED_BIT = 0x80
CARD_ID_MASK       = 0x7F

;; The upgrade overlay (transparent frame + yellow border/cost-badge patch)
;; is drawn as one extra masked sprite pass over the base card, in whatever
;; routine draws that card (gc_draw_card, game/combat.s) — never a full
;; second copy of the 28-card sheet. Appended as the LAST frame of
;; assets/cards.png (frame 28, `_s_cards_28`), so its index is exactly
;; CARDS_COUNT — verified against the sheet after regenerating cards.h
;; (29 frames total, 2026-08-21).
CARD_OVERLAY_FRAME = CARDS_COUNT

;; gc_draw_card_desc (cards_data.s) — shared "NAME: effect" description
;; renderer (split-colour by CARD_UPGRADED_BIT), used by game/combat.s
;; (hand selection) and game/reward.s (post-combat reward), and meant for
;; the future market screen. See its own header comment in cards_data.s
;; for the calling convention.
