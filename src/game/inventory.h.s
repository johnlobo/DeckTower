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
;;  in-row UI, see game/combat.s). Modal: captures the box's own background
;;  pixels, draws 3 potion icons + an arrow cursor + a name/hint line
;;  (both now INSIDE the box), restores the captured pixels on close. Never
;;  changes _app_state — game/app.s gates every screen's normal per-frame
;;  dispatch behind inventory_state instead.
;;
;;  The box is now sized to fit the LONGEST potion name ("FRASCO DE
;;  FIRMEZA"/"EXTRACTO VENENOSO", 17 chars = 34 bytes at FONT_WIDTH=2)
;;  plus margins, on one line inside the box — no more abbreviating names
;;  or drawing text outside the box. That capture (38x66 = 2508 bytes) is
;;  far bigger than the shared 1312-byte _scratch_buf (sys/compression.h.s)
;;  has room for, so it does NOT go through _scratch_buf at all: it's
;;  streamed one screen row at a time through a tiny (INVENTORY_BOX_W-byte)
;;  staging array into extra RAM bank INVENTORY_BG_BANK (see inv_capture_bg/
;;  inv_restore_bg, game/inventory.s) — the same sys_mem_copy_to_bank/
;;  from_bank primitives sys/loader.s uses to seed cards/enemies/etc, just
;;  used here for a transient runtime capture instead of a build-time
;;  asset. Bank 3 is unused by anything else in this codebase (sl_payload_
;;  table only assigns banks 0-1; sound is fully resident, see CLAUDE.md's
;;  Sound section) — verified by grep, not assumed, before picking it.
;;  This overlay opens/closes rarely (a few times per run at most), so the
;;  per-row bank-copy loop's cost (66 tiny copies each way) is negligible;
;;  contrast with game/ui.s's per-card/per-icon staging buffers, which fire
;;  every redraw and were deliberately kept as fast resident copies instead.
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

;; Extra RAM bank used to hold the box's captured background pixels while
;; the overlay is open — see the header comment above. &4000 is the window
;; base; the whole 2508-byte capture fits comfortably in the bank's 16KB.
INVENTORY_BG_BANK      = 3
INVENTORY_BG_BANK_ADDR = 0x4000

;; Box grown 1 byte (2px) wider, all of it added on the LEFT (X-1, W+1) per
;; user direction ("2px mas ancha, pintala 1px a la izquierda") — the
;; right edge stays exactly where it was. ICON_X0/TEXT_X below add +1 to
;; their own BOX_X-relative offset to compensate, so every element inside
;; keeps the same ABSOLUTE screen position it had before this box resize.
INVENTORY_BOX_X = 20
INVENTORY_BOX_Y = 70

;; Black fill (pen 0 in PALETTE0 = firmware colour 0, confirmed against
;; assets/sprites/g_palette0.c's own "Firmware Palette Converted" comment
;; — pen index 0 is the first entry, firmware colour 0). Deliberately NOT
;; MSG_FILL_PEN (bright blue, sys/messages.h.s) — this box wants black,
;; message banners want blue.
INVENTORY_FILL_PEN = 0
INVENTORY_BOX_W = 39   ;; bytes — fits the longest potion name (34 bytes)
                        ;; plus a 2px (1B) margin each side, +1B extra on
                        ;; the left (see INVENTORY_BOX_X)
INVENTORY_BOX_H = 65   ;; px — arrow row (17) + icon row (16) + gap (4) +
                        ;; name line (9) + gap (3) + hint line (9) + margin (3)
                        ;;   = 17+16+4+9+3+9+3 = 61, +4px extra bottom margin.
                        ;; The Y constants below are what actually positions
                        ;; things; this just has to be >= where the hint
                        ;; line's bottom edge lands (INVENTORY_HINT_Y+9).

INVENTORY_ARROW_Y = INVENTORY_BOX_Y+2
INVENTORY_ICON_Y  = INVENTORY_BOX_Y+21
;; Icons+arrow: were centred at BOX_X+8 in the old 38B-wide box; BOX_X
;; moved 1B left, so +9 here keeps their ABSOLUTE position unchanged.
INVENTORY_ICON_X0 = INVENTORY_BOX_X+9
INVENTORY_ICON_X1 = INVENTORY_ICON_X0+8
INVENTORY_ICON_X2 = INVENTORY_ICON_X1+8

;; Name/hint line, now INSIDE the box. Text starts 2px right of the box's
;; own (ORIGINAL, pre-resize) left edge — was BOX_X+1 in the 38B-wide box;
;; BOX_X moved 1B left, so +2 here keeps the ABSOLUTE column unchanged.
INVENTORY_TEXT_X = INVENTORY_BOX_X+2
INVENTORY_TEXT_W = 36   ;; bytes available for text — computed against the
                         ;; box's ORIGINAL 38B width (BOX_W is now 39B,
                         ;; grown 1B on the left, see INVENTORY_BOX_X/W
                         ;; above; this value was intentionally NOT bumped
                         ;; to 37 since 36 already covers the longest name,
                         ;; 34B, with margin to spare)
INVENTORY_DESC_Y = INVENTORY_BOX_Y+41
INVENTORY_HINT_Y = INVENTORY_DESC_Y+12
