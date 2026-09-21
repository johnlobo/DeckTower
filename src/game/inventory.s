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

.module game_inventory

.include "cpctelera.h.s"
.include "game/inventory.h.s"
.include "globals.inc"

.area _DATA

inventory_state::   .db 0
inv_sel:             .db 0
inv_input_locked:    .db 0
inv_fill_pattern:    .db 0
inv_border_pattern:  .db 0
inv_slot_x:          .db 0
inv_sprite_ptr:      .dw 0
inv_potion_id:       .db 0
inv_name_ptr:        .dw 0
inv_hint_ptr:        .dw 0
inv_cap_row:         .db 0    ;; inv_capture_bg/inv_restore_bg loop counter
inv_bank_ptr:        .dw 0    ;; current dest/src address inside the bank

;; inv_row_stage -- one-row landing buffer for streaming the box capture
;; to/from extra RAM bank 3 (see inventory.h.s). MUST be its own pinned
;; area, never plain _DATA: plain _DATA links inside the 0x4000-0x7FFF
;; banking window (cfg/build_config.mk's own header comment on this), and
;; this buffer is passed directly as HL/DE to sys_mem_copy_to/from_bank —
;; if it landed inside the window, those calls would silently read/write
;; the paged-in bank instead of normal RAM (sys/mem.s's own documented
;; constraint). Pinned at 0xB9C0 by -Wl-b_INV_STAGE, cfg/build_config.mk.
.area _INV_STAGE
inv_row_stage: .ds INVENTORY_BOX_W

.area _DATA

inv_s_space_use:   .asciz "SPACE: USE"
inv_s_combat_only: .asciz "COMBAT ONLY"
inv_s_empty:       .asciz "EMPTY"

.area _CODE

;;-----------------------------------------------------------------
;;
;; game_inventory_open
;;
;;  Captures the box's background, draws the fill+border, then the 3
;;  potion icons, the selector arrow, and the description line. Call from
;;  any non-combat screen's own key handling on Key_I.
;;  Modified: AF, BC, DE, HL
;;
game_inventory_open::
    ld a, #INVENTORY_STATE_OPEN
    ld (inventory_state), a
    xor a
    ld (inv_sel), a
    ld (inv_input_locked), a

    call inv_capture_bg

    ld h, #INVENTORY_FILL_PEN
    ld l, #INVENTORY_FILL_PEN
    call sys_render_pen_solid_byte
    ld a, l
    ld (inv_fill_pattern), a
    cpctm_screenPtr_asm de, 0xC000, INVENTORY_BOX_X, INVENTORY_BOX_Y
    ld c, #INVENTORY_BOX_W
    ld b, #(INVENTORY_BOX_H+1)
    ld a, (inv_fill_pattern)
    call cpct_drawSolidBox_asm

    ld h, #MSG_BORDER_PEN
    ld l, #MSG_BORDER_PEN
    call sys_render_pen_solid_byte
    ld a, l
    ld (inv_border_pattern), a
    cpctm_screenPtr_asm de, 0xC000, INVENTORY_BOX_X, INVENTORY_BOX_Y
    ld c, #INVENTORY_BOX_W
    ld b, #INVENTORY_BOX_H
    ld a, (inv_border_pattern)
    ld l, #0
    call sys_render_draw_box

    call inv_draw_icons
    call inv_draw_selector
    jp inv_draw_desc

;;-----------------------------------------------------------------
;; inv_capture_bg (internal) — captures the box's background pixels
;;   (INVENTORY_BOX_W x (INVENTORY_BOX_H+1)) one screen row at a time into
;;   INVENTORY_BG_BANK, via the tiny inv_row_stage landing buffer. See
;;   inventory.h.s's header comment for why this goes through a bank
;;   instead of a resident buffer. inv_cap_row/inv_bank_ptr are stashed in
;;   memory, not registers, because they must survive calls to
;;   cpct_getScreenPtr_asm/cpct_getScreenToSprite_asm/sys_mem_copy_to_bank,
;;   all of which clobber BC/DE/HL (same gotcha as sys_util_h_times_e,
;;   CLAUDE.md).
;;   Modified: AF, BC, DE, HL
inv_capture_bg:
    ld hl, #INVENTORY_BG_BANK_ADDR
    ld (inv_bank_ptr), hl
    xor a
    ld (inv_cap_row), a
icb_loop:
    ld a, (inv_cap_row)
    add a, #INVENTORY_BOX_Y
    ld b, a
    ld c, #INVENTORY_BOX_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ld de, #inv_row_stage
    ld c, #INVENTORY_BOX_W
    ld b, #1
    call cpct_getScreenToSprite_asm

    ld a, #INVENTORY_BG_BANK
    ld hl, #inv_row_stage
    ld de, (inv_bank_ptr)
    ld bc, #INVENTORY_BOX_W
    call sys_mem_copy_to_bank

    ld hl, (inv_bank_ptr)
    ld de, #INVENTORY_BOX_W
    add hl, de
    ld (inv_bank_ptr), hl

    ld a, (inv_cap_row)
    inc a
    ld (inv_cap_row), a
    cp #(INVENTORY_BOX_H+1)
    jp nz, icb_loop
    ret

;;-----------------------------------------------------------------
;; inv_restore_bg (internal) — reverse of inv_capture_bg: streams the
;;   captured rows back out of INVENTORY_BG_BANK and redraws them, real
;;   pixels, no solid-fill erase — see game_inventory_close.
;;   Modified: AF, BC, DE, HL
inv_restore_bg:
    ld hl, #INVENTORY_BG_BANK_ADDR
    ld (inv_bank_ptr), hl
    xor a
    ld (inv_cap_row), a
irb_loop:
    ld a, #INVENTORY_BG_BANK
    ld hl, (inv_bank_ptr)
    ld de, #inv_row_stage
    ld bc, #INVENTORY_BOX_W
    call sys_mem_copy_from_bank

    ld a, (inv_cap_row)
    add a, #INVENTORY_BOX_Y
    ld b, a
    ld c, #INVENTORY_BOX_X
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #inv_row_stage
    ld c, #INVENTORY_BOX_W
    ld b, #1
    call cpct_drawSprite_asm

    ld hl, (inv_bank_ptr)
    ld de, #INVENTORY_BOX_W
    add hl, de
    ld (inv_bank_ptr), hl

    ld a, (inv_cap_row)
    inc a
    ld (inv_cap_row), a
    cp #(INVENTORY_BOX_H+1)
    jp nz, irb_loop
    ret

;;-----------------------------------------------------------------
;; inv_draw_icons (internal) — draws (or blanks) all 3 slot icons.
;;   Modified: AF, BC, DE, HL
inv_draw_icons:
    ld a, (run_potions+0)
    ld b, #INVENTORY_ICON_X0
    call inv_draw_one_icon
    ld a, (run_potions+1)
    ld b, #INVENTORY_ICON_X1
    call inv_draw_one_icon
    ld a, (run_potions+2)
    ld b, #INVENTORY_ICON_X2
    jp inv_draw_one_icon

;;-----------------------------------------------------------------
;; inv_draw_one_icon (internal)
;;   Input: A = potion id or POTION_EMPTY, B = icon x
;;   Modified: AF, BC, DE, HL
inv_draw_one_icon:
    cp #POTION_EMPTY
    jp nz, idoi_draw
    ld c, b
    ld b, #INVENTORY_ICON_Y
    ld d, #S_POTIONS_HEIGHT
    ld e, #S_POTIONS_WIDTH
    jp gc_erase_row
idoi_draw:
    push af
    ld a, b
    ld (inv_slot_x), a
    pop af
    ld h, a
    ld e, #(S_POTIONS_WIDTH*S_POTIONS_HEIGHT)
    call sys_util_h_times_e
    ld de, #_s_potions_0
    add hl, de
    ld (inv_sprite_ptr), hl

    ld a, (inv_slot_x)
    ld c, a
    ld b, #INVENTORY_ICON_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl

    ld hl, (inv_sprite_ptr)
    ld c, #S_POTIONS_WIDTH
    ld b, #S_POTIONS_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; inv_draw_selector (internal) — arrow above inv_sel's icon.
;;   Modified: AF, BC, DE, HL
inv_draw_selector:
    ld b, #INVENTORY_ARROW_Y
    ld c, #INVENTORY_ICON_X0
    ld d, #S_ARROW_HEIGHT
    ld e, #(INVENTORY_ICON_X2-INVENTORY_ICON_X0+S_POTIONS_WIDTH)
    call gc_erase_row

    ld a, (inv_sel)
    or a
    jp z, ids_x0
    cp #1
    jp z, ids_x1
    ld a, #INVENTORY_ICON_X2
    jp ids_have_x
ids_x1:
    ld a, #INVENTORY_ICON_X1
    jp ids_have_x
ids_x0:
    ld a, #INVENTORY_ICON_X0
ids_have_x:
    ld c, a
    ld b, #INVENTORY_ARROW_Y
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld hl, #_s_arrow
    ld c, #S_ARROW_WIDTH
    ld b, #S_ARROW_HEIGHT
    jp cpct_drawSprite_asm

;;-----------------------------------------------------------------
;; inv_draw_desc (internal) — selected potion's name + usability hint,
;;   now INSIDE the box (captured/restored along with everything else —
;;   see inv_capture_bg/inv_restore_bg). The gc_erase_row calls here are
;;   just to clear the PREVIOUS selection's text before drawing the new
;;   one while the overlay stays open (cursor move) — not a background
;;   restore, that's what inv_restore_bg is for on close.
;;   Modified: AF, BC, DE, HL
inv_draw_desc:
    ld b, #INVENTORY_DESC_Y
    ld c, #INVENTORY_TEXT_X
    ld d, #9
    ld e, #INVENTORY_TEXT_W
    call gc_erase_row
    ld b, #INVENTORY_HINT_Y
    ld c, #INVENTORY_TEXT_X
    ld d, #9
    ld e, #INVENTORY_TEXT_W
    call gc_erase_row

    ld a, (inv_sel)
    ld hl, #run_potions
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    cp #POTION_EMPTY
    jp z, idd_empty
    ld (inv_potion_id), a

    ld a, (inv_potion_id)
    add a, a
    ld hl, #gc_potion_name
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld (inv_name_ptr), hl

    cpctm_screenPtr_asm de, 0xC000, INVENTORY_TEXT_X, INVENTORY_DESC_Y
    ld hl, (inv_name_ptr)
    ld c, #0
    call sys_text_draw_string

    ld a, (inv_potion_id)
    ld hl, #gc_potion_out_of_combat
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    or a
    ld hl, #inv_s_space_use
    jp nz, idd_hint_have
    ld hl, #inv_s_combat_only
idd_hint_have:
    jp idd_hint_draw
idd_empty:
    ld hl, #inv_s_empty
idd_hint_draw:
    ld (inv_hint_ptr), hl
    cpctm_screenPtr_asm de, 0xC000, INVENTORY_TEXT_X, INVENTORY_HINT_Y
    ld hl, (inv_hint_ptr)
    ld c, #0
    jp sys_text_draw_string

;;-----------------------------------------------------------------
;;
;; game_inventory_update
;;
;;  Called once/frame while inventory_state==INVENTORY_STATE_OPEN (see
;;  app.s wiring below). Left/Right moves inv_sel (clamp, no wrap). Space
;;  on a filled, out-of-combat-usable slot runs it (self-only — every
;;  out-of-combat potion today, just Cantimplora, is self-only) and
;;  removes it; on a combat-only or empty slot, no-op. Esc closes.
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_inventory_update::
    ld a, (inv_input_locked)
    or a
    jp z, giu_dispatch
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (inv_input_locked), a
    ret
giu_dispatch:
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jp z, giu_right
    ld a, (inv_sel)
    or a
    jp z, giu_locked
    dec a
    ld (inv_sel), a
    call inv_draw_selector
    call inv_draw_desc
    jp giu_locked
giu_right:
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    jp z, giu_space
    ld a, (inv_sel)
    cp #(POTION_INVENTORY_MAX-1)
    jp z, giu_locked
    inc a
    ld (inv_sel), a
    call inv_draw_selector
    call inv_draw_desc
    jp giu_locked
giu_space:
    ld hl, #Key_Space
    call cpct_isKeyPressed_asm
    or a
    jp z, giu_esc
    ld a, (inv_sel)
    ld hl, #run_potions
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    cp #POTION_EMPTY
    jp z, giu_locked
    ld hl, #gc_potion_out_of_combat
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    or a
    jp z, giu_locked

    ld a, (inv_sel)
    ld hl, #run_potions
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    add a, a
    ld hl, #gc_potion_bytecode
    ld e, a
    ld d, #0
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld ix, #pc_state
    ld iy, #pc_state
    call sys_bytecode_run

    ;; Defensive hygiene (whole-branch review finding): only Cantimplora
    ;; (OP_HEAL) is reachable out of combat today, so sys_bytecode_pending_
    ;; draw can't actually be nonzero here yet — but nothing consumes it on
    ;; this path (there's no hand to draw into anyway), so a future
    ;; out-of-combat OP_DRAW potion would silently leak the count into
    ;; whatever combat runs next. Clear it unconditionally.
    xor a
    ld (sys_bytecode_pending_draw), a

    ld a, (inv_sel)
    call game_run_remove_potion
    call inv_draw_icons
    call inv_draw_selector
    call inv_draw_desc
    call game_combat_draw_topbar
    jp giu_locked
giu_esc:
    ld hl, #Key_Esc
    call cpct_isKeyPressed_asm
    or a
    ret z
    jp game_inventory_close
giu_locked:
    ld a, #1
    ld (inv_input_locked), a
    ret

;;-----------------------------------------------------------------
;; game_inventory_close (internal) — restores the captured background
;;   (box + name/hint line, all one region now) via inv_restore_bg. Real
;;   pixel restore, not a solid-fill erase — see inventory.h.s.
;;   Modified: AF, BC, DE, HL
game_inventory_close:
    call inv_restore_bg
    xor a
    ld (inventory_state), a
    ret
