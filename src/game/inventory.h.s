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
;;  game/inventory.h.s — out-of-combat potion inventory overlay ('I' key,
;;  wired from map/rest/market/event/chest — NOT combat, which has its own
;;  in-row UI, see game/combat.s). Modal: captures the small box's own
;;  background pixels (same technique as sys/messages.s — see its own
;;  header comment), draws 3 potion icons + an arrow cursor + a
;;  description line, restores the captured pixels on close. Never
;;  changes _app_state — game/app.s gates every screen's normal per-frame
;;  dispatch behind inventory_state instead.
;;
;;  Shows ICONS, not potion names, inside the captured/restored box — a
;;  3-line text box with full potion names needs ~1900+ bytes, more than
;;  the shared 1312-byte _scratch_buf (sys/compression.h.s) has room for.
;;  The description line below the box (potion name + usability hint) is
;;  NOT part of the captured region — it's freshly erased/redrawn on every
;;  cursor move via gc_erase_row, the same call inv_draw_desc already uses
;;  before each redraw. On close, game_inventory_close explicitly erases
;;  both the desc and hint lines the same way (they DO need cleanup —
;;  they're just cleaned up directly instead of via the box's own capture/
;;  restore, since this overlay sits transiently on top of a screen that
;;  never redraws that exact pixel region on its own afterward, unlike a
;;  screen's own permanent description line that it keeps refreshing every
;;  frame its state changes).
;;==============================================================================

.include "config.h.s"            ;; S_ARROW_WIDTH/HEIGHT — standalone-compile
.include "game/potions_data.h.s" ;; POTION_EMPTY/POTION_INVENTORY_MAX
.include "sys/messages.h.s"      ;; MSG_FILL_PEN/MSG_BORDER_PEN

;; S_POTIONS_WIDTH/HEIGHT — game/ui.s defines these too, but as local
;; (non-.h.s) constants private to its own gdps_one_slot, so they aren't
;; visible here. Same values (assets/sprites/potions.png, 12x16px/6B-wide
;; mode-0 frames) — kept in sync by hand, same convention as every other
;; sprite-dimension pair in this codebase (S_ARROW_WIDTH/HEIGHT etc).
S_POTIONS_WIDTH  = 6    ;; bytes (12px, mode 0)
S_POTIONS_HEIGHT = 16   ;; px

INVENTORY_STATE_CLOSED = 0
INVENTORY_STATE_OPEN   = 1

INVENTORY_BOX_X = 27
INVENTORY_BOX_Y = 70
INVENTORY_BOX_W = 26   ;; bytes — 3 icons (6B each) + 2 gaps (2B each) + 2B
                        ;; margin each side = 18+4+4 = 26
INVENTORY_BOX_H = 40   ;; px — arrow row (17) + icon row (16) + margins

INVENTORY_ARROW_Y = INVENTORY_BOX_Y+2
INVENTORY_ICON_Y  = INVENTORY_BOX_Y+21
INVENTORY_ICON_X0 = INVENTORY_BOX_X+2
INVENTORY_ICON_X1 = INVENTORY_ICON_X0+8
INVENTORY_ICON_X2 = INVENTORY_ICON_X1+8

INVENTORY_DESC_Y = INVENTORY_BOX_Y+INVENTORY_BOX_H+4
INVENTORY_HINT_Y = INVENTORY_DESC_Y+12
