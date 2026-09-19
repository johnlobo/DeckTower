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

.module game_map

.include "cpctelera.h.s"
.include "game/map.h.s"
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

game_map_grid::            .ds MAP_STEPS*MAP_BRANCHES

;; Fixed graph (per user direction: connections are a fixed shape, only node
;; TYPE is procedural). One byte per (step,branch), bit N set = connects to
;; branch N in step+1. Hand-authored so every branch has an incoming edge and
;; an outgoing edge; the last row always converges into the boss (bit0 only).
;; Redrawn from the user's hand-authored diagram (design/... reference, see chat).
game_map_conn:: .db 0b00111, 0b00111, 0b00111, 0b01000, 0b10000
                .db 0b00001, 0b00110, 0b00110, 0b01000, 0b10000
                .db 0b00011, 0b00011, 0b00100, 0b11000, 0b11000
                .db 0b00001, 0b00010, 0b01100, 0b01100, 0b10000
                .db 0b00011, 0b00010, 0b11100, 0b11100, 0b11100
                .db 0b00001, 0b00001, 0b00001, 0b00001, 0b00001

game_map_cursor_step::       .db 0
game_map_cursor_branch::     .db 0
game_map_started::          .db 0   ;; 0 = not placed on a node yet (choosing among all of step 0)
game_map_candidates::        .ds MAP_BRANCHES
game_map_candidate_count::   .db 0
game_map_candidate_sel::     .db 0
game_map_input_locked:      .db 0
gm_pattern_tmp:              .db 0

;; Scratch shared by generation and rendering (never run concurrently).
gmr_step:  .db 0
gmr_branch: .db 0
gmr_type:   .db 0

gmsp_tmp: .db 0
gmrc_minx: .db 0
gmrc_hwidth: .db 0
gmrc_mask: .db 0
gmrc_gap_y: .db 0
gmrc_src_x: .db 0
gmrc_tgt_x: .db 0

;; Row-gap geometry, inset so connectors stop at the node border instead of
;; touching the icon (user feedback: connectors were entering the node).
GAP_HEIGHT = MAP_ROW_SPACING-S_NODES_HEIGHT-4
GAP_HALF   = GAP_HEIGHT/2


;; _nodes_buf -- resident 72-byte staging buffer for one node-icon frame
;; (nodes.png), copied out of extra-RAM NODES_BANK by game_map_render_node.
;; Own area so build_config.mk can pin it with -Wl-b_NODES_BUF (0xB770).
.area _NODES_BUF
_nodes_buf:: .ds S_NODES_FRAME_BYTES

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;; gmr_grid_index (internal)
;;   a = gmr_step*MAP_BRANCHES + gmr_branch
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------
gmr_grid_index:
    ld h, #MAP_BRANCHES
    ld a, (gmr_step)
    ld e, a
    call sys_util_h_times_e   ;; l = step*MAP_BRANCHES
    ld a, l
    ld b, a
    ld a, (gmr_branch)
    add a, b
    ret

;;-----------------------------------------------------------------
;;
;; game_map_generate_type
;;
;;  Weighted random room type for a middle step (never step 0 or the boss step).
;;  Input:  A = step
;;  Output: A = node type
;;  Modified: AF, BC, DE, HL
;;
game_map_generate_type::
    ld b, a                       ;; save step
    ld a, #7
    call sys_util_get_random_number   ;; a = 0..7
    cp #3
    jr c, gmgt_combat              ;; 0,1,2 -> combat
    cp #3
    jr nz, gmgt_not3
    ld a, b
    cp #(MAP_STEPS-2)               ;; last middle step: no élite, falls back to combat
    jr z, gmgt_combat
    ld a, #NODE_ELITE
    ret
gmgt_not3:
    cp #4
    jr nz, gmgt_not4
    ld a, #NODE_MARKET
    ret
gmgt_not4:
    cp #5
    jr nz, gmgt_not5
    ld a, #NODE_REST
    ret
gmgt_not5:
    cp #6
    jr nz, gmgt_not6
    ld a, #NODE_CHEST
    ret
gmgt_not6:
    ld a, #NODE_EVENT
    ret
gmgt_combat:
    ld a, #NODE_COMBAT
    ret

;;-----------------------------------------------------------------
;;
;; game_map_init
;;
;;  Generates a fresh graph and renders it. See game/map.h.s for the
;;  documented simplifications versus DESIGN.md's full rule set.
;;  Modified: AF, BC, DE, HL
;;
game_map_init::
    ;; step 0: always all MAP_BRANCHES active, always NODE_COMBAT
    ld hl, #game_map_grid
    ld b, #MAP_BRANCHES
gmi_s0_loop:
    ld (hl), #NODE_COMBAT
    inc hl
    djnz gmi_s0_loop

    ;; steps 1..MAP_STEPS-2: random type per branch
    ld a, #1
    ld (gmr_step), a
gmi_mid_step_loop:
    ld a, (gmr_step)
    cp #(MAP_STEPS-1)
    jr nc, gmi_mid_done
    ld b, #MAP_BRANCHES
gmi_mid_branch_loop:
    push bc
    push hl
    ld a, (gmr_step)
    call game_map_generate_type
    pop hl
    pop bc
    ld (hl), a
    inc hl
    djnz gmi_mid_branch_loop
    ld a, (gmr_step)
    inc a
    ld (gmr_step), a
    jr gmi_mid_step_loop
gmi_mid_done:
    ;; step MAP_STEPS-1: single boss node
    ld (hl), #NODE_BOSS
    inc hl
    ld b, #(MAP_BRANCHES-1)
gmi_boss_empty_loop:
    ld (hl), #NODE_EMPTY
    inc hl
    djnz gmi_boss_empty_loop

    ;; connections are the fixed game_map_conn table (see _DATA above) —
    ;; nothing to generate, only the types above are procedural.
    xor a
    ld (game_map_cursor_step), a
    ld (game_map_cursor_branch), a
    ld (game_map_started), a
    ld (game_map_input_locked), a
    call game_map_build_candidates
    jp game_map_render_all

;;-----------------------------------------------------------------
;;
;; game_map_build_candidates
;;
;;  Rebuilds game_map_candidates/count/sel. Before the player has picked a
;;  starting node (game_map_started=0), every branch of step 0 is a candidate.
;;  After that, candidates come from the cursor's connection mask, same as
;;  before.
;;  Modified: AF, BC, DE, HL
;;
game_map_build_candidates::
    xor a
    ld (game_map_candidate_count), a
    ld (game_map_candidate_sel), a

    ld a, (game_map_started)
    or a
    jr nz, gmbc_started
    ld hl, #game_map_candidates
    ld b, #0
gmbc_start_loop:
    ld a, b
    cp #MAP_BRANCHES
    jr nc, gmbc_start_done
    ld (hl), a
    inc hl
    inc b
    jr gmbc_start_loop
gmbc_start_done:
    ld a, #MAP_BRANCHES
    ld (game_map_candidate_count), a
    ret

gmbc_started:
    ld a, (game_map_cursor_step)
    cp #(MAP_STEPS-1)
    ret z                          ;; at the boss node: no further moves

    ld (gmr_step), a
    ld a, (game_map_cursor_branch)
    ld (gmr_branch), a
    call gmr_grid_index
    ld hl, #game_map_conn
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                     ;; a = connection bitmask

    ld hl, #game_map_candidates
    ld b, #0
    bit 0, a
    jr z, gmbc_b1
    ld (hl), #0
    inc hl
    inc b
gmbc_b1:
    bit 1, a
    jr z, gmbc_b2
    ld (hl), #1
    inc hl
    inc b
gmbc_b2:
    bit 2, a
    jr z, gmbc_b3
    ld (hl), #2
    inc hl
    inc b
gmbc_b3:
    bit 3, a
    jr z, gmbc_b4
    ld (hl), #3
    inc hl
    inc b
gmbc_b4:
    bit 4, a
    jr z, gmbc_done
    ld (hl), #4
    inc hl
    inc b
gmbc_done:
    ld a, b
    ld (game_map_candidate_count), a

    ;; Default the selection to whichever candidate sits straight above the
    ;; node we just came from (same branch as game_map_cursor_branch), not
    ;; always the lowest-numbered one — per user direction, climbing a step
    ;; should keep the cursor visually aligned instead of jumping to the
    ;; leftmost option. Falls back to candidate 0 (already set above) if
    ;; that branch isn't actually connected.
    ld a, (game_map_cursor_branch)
    ld hl, #game_map_candidates
    ld c, #0
gmbc_findsel_loop:
    ld a, c
    cp b                            ;; b = candidate_count, from just above
    jr nc, gmbc_findsel_done        ;; scanned all candidates, no match
    ld a, (game_map_cursor_branch)
    cp (hl)
    jr z, gmbc_findsel_match
    inc hl
    inc c
    jr gmbc_findsel_loop
gmbc_findsel_match:
    ld a, c
    ld (game_map_candidate_sel), a
gmbc_findsel_done:
    ret

;;-----------------------------------------------------------------
;;
;; game_map_calc_xy
;;
;;  Computes the numeric (x,y) screen position for a (step,branch) cell —
;;  step 0 at the bottom, boss step at the top (DeckHero orientation), branch
;;  as columns. Kept separate from game_map_get_screen_ptr so callers that need
;;  an offset position (e.g. the connector, which draws in the gap between two
;;  rows) can adjust x/y as plain numbers before forming the final address —
;;  much safer than nudging an already-formed CPC screen address by hand,
;;  since scanlines aren't linearly addressed.
;;  Input:  B = step, C = branch
;;  Output: B = y (px), C = x (bytes)
;;  Modified: AF, DE, HL (B, C become the output)
;;
game_map_calc_xy:
    push bc
    ld h, #MAP_ROW_SPACING
    ld a, #(MAP_STEPS-1)
    sub b                          ;; a = row index = (MAP_STEPS-1) - step (0=top)
    ld e, a
    call sys_util_h_times_e        ;; l = row*ROW_SPACING
    ld a, l
    add a, #MAP_Y_OFFSET
    ld (gmsp_tmp), a               ;; stash y — sys_util_h_times_e's `ld d,#0` would
                                    ;; clobber it if kept in D across the next call
    pop bc
    ld h, #MAP_COL_SPACING
    ld e, c
    call sys_util_h_times_e        ;; l = branch*spacing
    ld a, l
    add a, #MAP_X_OFFSET
    ld c, a                        ;; c = x bytes
    ld a, (gmsp_tmp)
    ld b, a                        ;; b = y px
    ret

;;-----------------------------------------------------------------
;;
;; game_map_get_screen_ptr
;;   Input:  B = step, C = branch
;;   Output: HL = front-buffer screen address
;;   Modified: AF, BC, DE, HL
;;
game_map_get_screen_ptr::
    call game_map_calc_xy
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ret

;;-----------------------------------------------------------------
;; game_map_step_y (internal)
;;   Input:  A = step
;;   Output: A = y (px) of that step's icon top
;;   Modified: BC, DE, HL
game_map_step_y:
    push bc
    ld b, a
    ld h, #MAP_ROW_SPACING
    ld a, #(MAP_STEPS-1)
    sub b
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MAP_Y_OFFSET
    pop bc
    ret

;;-----------------------------------------------------------------
;; game_map_branch_x (internal)
;;   Input:  A = branch
;;   Output: A = x (bytes), centred on that column's icon
;;   Modified: BC, DE, HL
game_map_branch_x:
    push bc
    ld h, #MAP_COL_SPACING
    ld e, a
    call sys_util_h_times_e
    ld a, l
    add a, #MAP_X_OFFSET
    add a, #(S_NODES_WIDTH/2)
    pop bc
    ret

;;-----------------------------------------------------------------
;;
;; game_map_render_node
;;
;;  Draws the node icon for (gmr_step, gmr_branch, gmr_type).
;;  Modified: AF, BC, DE, HL
;;
game_map_render_node::
    ld a, (gmr_step)
    ld b, a
    ld a, (gmr_type)
    cp #NODE_BOSS
    jr nz, gmrn_branch_ok
    ld a, #BOSS_CENTER_BRANCH       ;; boss renders centred, not at its stored branch 0
    jr gmrn_branch_set
gmrn_branch_ok:
    ld a, (gmr_branch)
gmrn_branch_set:
    ld c, a
    call game_map_calc_xy          ;; b=y, c=x — icon's own position
    push bc                        ;; save icon x,y for the icon draw below
    ld a, c
    sub #1                          ;; border x = icon x - 1 byte (half of the +2 width pad)
    ld c, a
    ld a, b
    sub #2                           ;; border y = icon y - 2 px (half of the +4 height pad)
    ld b, a
    push bc                        ;; save border x,y across the pattern-byte call
    ld h, #1                       ;; pen 1 (both pixels), solid — verify colour in emulator
    ld l, #1
    call sys_render_pen_solid_byte        ;; l = solid mode-0 pattern byte (clobbers AF,BC,DE,HL)
    ld a, l
    ld (gm_pattern_tmp), a
    pop bc                         ;; border x,y restored
    ld de, #0xC000
    call cpct_getScreenPtr_asm     ;; hl = border origin (centred on the icon)
    ex de, hl
    ld b, #(S_NODES_HEIGHT+4)
    ld c, #(S_NODES_WIDTH+2)
    ld a, (gm_pattern_tmp)
    ld l, #0                        ;; border only, no fill
    call sys_render_draw_box
    pop bc                         ;; icon x,y restored
    ld de, #0xC000
    call cpct_getScreenPtr_asm     ;; hl = icon origin
    ex de, hl                      ;; de = icon dst
    ld a, (gmr_type)
    cp #NODE_BOSS
    jr nz, gmrn_icon_ok
    ld a, #NODE_BOSS_ICON           ;; no dedicated boss sprite yet — see map.h.s
gmrn_icon_ok:
    ;; select frame A of the node-icon sheet out of extra-RAM NODES_BANK.
    ;; hl = A * S_NODES_FRAME_BYTES  (A = 0..8, so <= 0x240)
    ld hl, #0
    ld bc, #S_NODES_FRAME_BYTES
    or a
    jr z, gmrn_off_done
gmrn_off_loop:
    add hl, bc
    dec a
    jr nz, gmrn_off_loop
gmrn_off_done:
    ld bc, #(0x4000 + NODES_BANK_OFF)
    add hl, bc                     ;; hl = banking-window addr of this frame

    push de                        ;; icon screen dest — sys_mem_copy_from_bank clobbers DE
    ld de, #_nodes_buf
    ld bc, #S_NODES_FRAME_BYTES
    ld a, #NODES_BANK
    call sys_mem_copy_from_bank
    pop de

    ld hl, #_nodes_buf
    ld c, #S_NODES_WIDTH
    ld b, #S_NODES_HEIGHT
    call cpct_drawSprite_asm
    ret

;;-----------------------------------------------------------------
;;
;; game_map_render_connectors
;;
;;  For every set bit in a node's connection mask, draws a vertical stub down
;;  by the source column, a vertical stub up by the target column, and (if
;;  they differ) a horizontal bar joining them at the midpoint of the gap —
;;  proper right-angle routing instead of a single fixed-shape stub. The gap
;;  is inset from both node borders (GAP_HEIGHT) so the bars stop at the frame
;;  instead of entering the node (user feedback).
;;  Modified: AF, BC, DE, HL
;;
game_map_render_connectors::
    ld h, #1                        ;; pen 1, same as the node border — verify colour in emulator
    ld l, #1
    call sys_render_pen_solid_byte         ;; l = pattern byte, computed once for the whole pass
    ld a, l
    ld (gm_pattern_tmp), a

    xor a
    ld (gmr_step), a
gmrc_step_loop:
    ld a, (gmr_step)
    cp #(MAP_STEPS-1)
    ret nc
    xor a
    ld (gmr_branch), a
gmrc_branch_loop:
    ld a, (gmr_branch)
    cp #MAP_BRANCHES
    jr nc, gmrc_next_step
    call gmr_grid_index
    ld hl, #game_map_conn
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gmrc_mask), a
    or a
    jr z, gmrc_next_branch

    ;; shared geometry for this node's gap
    ld a, (gmr_step)
    inc a
    call game_map_step_y            ;; a = y(top of the row above)
    add a, #(S_NODES_HEIGHT+2)      ;; + border padding: inset start of the gap
    ld (gmrc_gap_y), a
    ld a, (gmr_branch)
    call game_map_branch_x
    ld (gmrc_src_x), a

    ld a, (gmrc_mask)
    bit 0, a
    call nz, gmrc_draw_edge0
    ld a, (gmrc_mask)
    bit 1, a
    call nz, gmrc_draw_edge1
    ld a, (gmrc_mask)
    bit 2, a
    call nz, gmrc_draw_edge2
    ld a, (gmrc_mask)
    bit 3, a
    call nz, gmrc_draw_edge3
    ld a, (gmrc_mask)
    bit 4, a
    call nz, gmrc_draw_edge4

gmrc_next_branch:
    ld a, (gmr_branch)
    inc a
    ld (gmr_branch), a
    jr gmrc_branch_loop
gmrc_next_step:
    ld a, (gmr_step)
    inc a
    ld (gmr_step), a
    jr gmrc_step_loop

gmrc_draw_edge0:
    ld a, #0
    jr gmrc_draw_edge
gmrc_draw_edge1:
    ld a, #1
    jr gmrc_draw_edge
gmrc_draw_edge2:
    ld a, #2
    jr gmrc_draw_edge
gmrc_draw_edge3:
    ld a, #3
    jr gmrc_draw_edge
gmrc_draw_edge4:
    ld a, #4
    ;; fall through

;; gmrc_draw_edge (internal)
;;   Input: A = target branch. Reads gmrc_src_x/gmrc_gap_y/gmr_branch.
;;   Modified: AF, BC, DE, HL
gmrc_draw_edge:
    ld b, a                          ;; save target branch (may be overridden below)
    ld a, (gmr_step)
    inc a
    cp #(MAP_STEPS-1)
    jr nz, gmrc_edge_target_ok
    ld b, #BOSS_CENTER_BRANCH         ;; connecting into the boss row: use its visual centre
gmrc_edge_target_ok:
    ld a, b
    call game_map_branch_x
    ld (gmrc_tgt_x), a
    ld b, a                          ;; b = target x
    ld a, (gmrc_src_x)
    cp b
    jr z, gmrc_straight

    ;; diagonal: vertical stub at source (lower half of the gap)
    ld a, (gmrc_src_x)
    ld c, a
    ld a, (gmrc_gap_y)
    add a, #GAP_HALF
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #GAP_HALF
    ld c, #1
    ld a, (gm_pattern_tmp)
    call cpct_drawSolidBox_asm

    ;; vertical stub at target (upper half of the gap)
    ld a, (gmrc_tgt_x)
    ld c, a
    ld a, (gmrc_gap_y)
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #GAP_HALF
    ld c, #1
    ld a, (gm_pattern_tmp)
    call cpct_drawSolidBox_asm

    ;; horizontal bar joining them, at the midpoint of the gap
    ld a, (gmrc_src_x)
    ld b, a                          ;; b = src_x
    ld a, (gmrc_tgt_x)                ;; a = tgt_x
    cp b
    jr nc, gmrc_src_is_min
    ld c, a                          ;; c = min = tgt_x
    ld a, b
    sub c
    jr gmrc_h_width_done
gmrc_src_is_min:
    ld c, b                          ;; c = min = src_x
    sub b                             ;; a = tgt_x - src_x
gmrc_h_width_done:
    inc a                             ;; +1 so it visually meets both stubs
    ld (gmrc_hwidth), a
    ld a, c
    ld (gmrc_minx), a
    ld a, (gmrc_minx)
    ld c, a
    ld a, (gmrc_gap_y)
    add a, #GAP_HALF
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #2
    ld a, (gmrc_hwidth)
    ld c, a
    ld a, (gm_pattern_tmp)
    call cpct_drawSolidBox_asm
    ret

gmrc_straight:
    ld a, (gmrc_src_x)
    ld c, a
    ld a, (gmrc_gap_y)
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #GAP_HEIGHT
    ld c, #1
    ld a, (gm_pattern_tmp)
    call cpct_drawSolidBox_asm
    ret

;;-----------------------------------------------------------------
;;
;; game_map_draw_selection
;;
;;  The single yellow selector box, over whichever node Space would move to.
;;  Before game_map_started, that's game_map_candidates[sel] at step 0;
;;  afterwards it's game_map_candidates[sel] at cursor_step+1. No-op at the
;;  boss (no candidates left).
;;  Modified: AF, BC, DE, HL
;;
;;-----------------------------------------------------------------
;;
;; game_map_get_target_type
;;
;;  See map.h.s.
;;
game_map_get_target_type::
    ld a, (game_map_candidate_count)
    or a
    jr nz, gmgtt_have_candidate
    ld a, #NODE_COMBAT              ;; no candidates (shouldn't happen when
    ret                              ;; Space is pressed, but a safe default)
gmgtt_have_candidate:
    ld a, (game_map_candidate_sel)
    ld hl, #game_map_candidates
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; a = selected branch
    ld (gmr_branch), a

    ld a, (game_map_started)
    or a
    jr z, gmgtt_step0
    ld a, (game_map_cursor_step)
    inc a
    jr gmgtt_step_set
gmgtt_step0:
    xor a
gmgtt_step_set:
    ld (gmr_step), a

    call gmr_grid_index
    ld hl, #game_map_grid
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ret

game_map_draw_selection::
    ld a, (game_map_candidate_count)
    or a
    ret z

    ld a, (game_map_candidate_sel)
    ld hl, #game_map_candidates
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)                      ;; a = selected branch
    ld (gmr_branch), a

    ld a, (game_map_started)
    or a
    jr z, gmds_step0
    ld a, (game_map_cursor_step)
    inc a
    jr gmds_step_set
gmds_step0:
    xor a
gmds_step_set:
    ld (gmr_step), a

    ld b, a
    cp #(MAP_STEPS-1)
    jr nz, gmds_branch_ok
    ld a, #BOSS_CENTER_BRANCH       ;; boss renders centred, not at its stored branch 0
    jr gmds_branch_set
gmds_branch_ok:
    ld a, (gmr_branch)
gmds_branch_set:
    ld c, a
    call game_map_calc_xy          ;; b=y, c=x — selected icon's own position
    ld a, c
    sub #2                          ;; border x = icon x - 2 bytes (half of the +4 width pad;
    ld c, a                         ;; bigger than the node's own +4/+2 border, so it's visible
    ld a, b                         ;; around it)
    sub #3                           ;; border y = icon y - 3 px (half of the +6 height pad)
    ld b, a
    push bc
    ld h, #8                        ;; pen 8 = firmware colour 24, bright yellow in the current
    ld l, #8                        ;; PALETTE0 (2026-08-21 repalette moved bright yellow from
                                     ;; pen 6, now Magenta, to pen 8 -- see cfg/image_conversion.mk)
    call sys_render_pen_solid_byte
    ld a, l
    ld (gm_pattern_tmp), a
    pop bc
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #(S_NODES_HEIGHT+6)
    ld c, #(S_NODES_WIDTH+4)
    ld a, (gm_pattern_tmp)
    ld l, #0                        ;; border only, no fill
    call sys_render_draw_box

    call gmr_grid_index
    ld hl, #game_map_grid
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gmr_type), a
    call game_map_render_node
    ret

;;-----------------------------------------------------------------
;;
;; game_map_erase_selection
;;
;;  Blacks out the current selection box's footprint, then redraws that node
;;  (icon + its own border) and the connectors, so moving the selector never
;;  needs a full-screen clear/redraw (user feedback: avoid repainting
;;  everything on every cursor move). Mirrors game_map_draw_selection's
;;  position math — call this BEFORE changing candidate_sel/cursor/started.
;;  Modified: AF, BC, DE, HL
;;
game_map_erase_selection:
    ld a, (game_map_candidate_count)
    or a
    ret z

    ld a, (game_map_candidate_sel)
    ld hl, #game_map_candidates
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gmr_branch), a

    ld a, (game_map_started)
    or a
    jr z, ges_step0
    ld a, (game_map_cursor_step)
    inc a
    jr ges_step_set
ges_step0:
    xor a
ges_step_set:
    ld (gmr_step), a

    ld b, a
    cp #(MAP_STEPS-1)
    jr nz, ges_branch_ok
    ld a, #BOSS_CENTER_BRANCH       ;; boss renders centred, not at its stored branch 0
    jr ges_branch_set
ges_branch_ok:
    ld a, (gmr_branch)
ges_branch_set:
    ld c, a
    call game_map_calc_xy          ;; b=y, c=x — selected icon's own position
    ld a, c
    sub #2
    ld c, a
    ld a, b
    sub #3
    ld b, a
    ld de, #0xC000
    call cpct_getScreenPtr_asm
    ex de, hl
    ld b, #(S_NODES_HEIGHT+7)        ;; +1 vs the drawn box: sys_render_draw_box's
                                      ;; border path does its own `inc b`, so the
                                      ;; border is 1 row taller than the height we
                                      ;; pass it — match that here or the bottom
                                      ;; edge survives the erase (user-reported trail)
    ld c, #(S_NODES_WIDTH+4)
    xor a                            ;; pattern 0 = pen0 = black, both pixels
    call cpct_drawSolidBox_asm

    call gmr_grid_index
    ld hl, #game_map_grid
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gmr_type), a
    call game_map_render_node
    jp game_map_render_connectors    ;; cheap; guards against the erase clipping a nearby connector

;;-----------------------------------------------------------------
;;
;; game_map_render_all
;;
;;  Clears the screen and draws every node, its connectors, and the cursor
;;  highlight. Called whenever the cursor or graph changes.
;;  Modified: AF, BC, DE, HL
;;
game_map_render_all::
    call game_draw_generic_background
    call game_combat_draw_topbar     ;; gold/level/step/deck — reused outside
                                      ;; combat, same as rest.s/node_
                                      ;; placeholder.s; MAP_Y_OFFSET (map.h.s)
                                      ;; already leaves room for it below
    xor a
    ld (gmr_step), a
gmra_step_loop:
    ld a, (gmr_step)
    cp #MAP_STEPS
    jp nc, gmra_nodes_done
    xor a
    ld (gmr_branch), a
gmra_branch_loop:
    ld a, (gmr_branch)
    cp #MAP_BRANCHES
    jr nc, gmra_next_step
    call gmr_grid_index
    ld hl, #game_map_grid
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (gmr_type), a
    cp #NODE_EMPTY
    jr z, gmra_next_branch
    call game_map_render_node
gmra_next_branch:
    ld a, (gmr_branch)
    inc a
    ld (gmr_branch), a
    jr gmra_branch_loop
gmra_next_step:
    ld a, (gmr_step)
    inc a
    ld (gmr_step), a
    jr gmra_step_loop
gmra_nodes_done:
    call game_map_render_connectors
    call game_map_draw_selection
    ret

;;-----------------------------------------------------------------
;;
;; game_map_cursor_next / game_map_cursor_prev
;;
;;  Cycle the selected candidate. Erases the old selection box and draws the
;;  new one instead of a full-screen redraw (user feedback).
;;  Modified: AF, BC, DE, HL
;;
game_map_cursor_next::
    ld a, (game_map_candidate_count)
    or a
    ret z
    call game_map_erase_selection
    ld a, (game_map_candidate_count)
    ld b, a
    ld a, (game_map_candidate_sel)
    inc a
    cp b
    jr c, gmcn_store
    xor a
gmcn_store:
    ld (game_map_candidate_sel), a
    jp game_map_draw_selection

game_map_cursor_prev::
    ld a, (game_map_candidate_count)
    or a
    ret z
    call game_map_erase_selection
    ld a, (game_map_candidate_sel)
    or a
    jr nz, gmcp_dec
    ld a, (game_map_candidate_count)
    dec a
    jr gmcp_store
gmcp_dec:
    dec a
gmcp_store:
    ld (game_map_candidate_sel), a
    jp game_map_draw_selection

;;-----------------------------------------------------------------
;;
;; game_map_confirm_move
;;
;;  Moves the cursor onto the selected candidate (data only — does NOT
;;  draw). The first confirm (before game_map_started) places it at step
;;  0 instead of advancing a step, since there's no prior position yet.
;;  Used to draw its own targeted erase/redraw here, but every actual
;;  call site (combat win, node_placeholder, rest — see game/app.s,
;;  node_placeholder.s, rest.s) calls this immediately before a FULL
;;  sys_render_clear_front_buffer + game_map_render_all, while the
;;  screen still shows the combat/rest/placeholder screen being left —
;;  that targeted draw was drawing map furniture over the wrong backdrop
;;  and got wiped a moment later anyway, visible as a brief flicker
;;  (user-reported). If a live/incremental caller is ever added, give it
;;  its own draw call instead of restoring one here.
;;  Modified: AF, BC, DE, HL
;;
game_map_confirm_move::
    ld a, (game_map_candidate_sel)
    ld hl, #game_map_candidates
    ld e, a
    ld d, #0
    add hl, de
    ld a, (hl)
    ld (game_map_cursor_branch), a

    ld a, (game_map_started)
    or a
    jr nz, gmcm_advance
    xor a
    ld (game_map_cursor_step), a    ;; first pick: land on step 0
    ld a, #1
    ld (game_map_started), a
    jr gmcm_done
gmcm_advance:
    ld a, (game_map_cursor_step)
    inc a
    ld (game_map_cursor_step), a
gmcm_done:
    jp game_map_build_candidates

;;-----------------------------------------------------------------
;;
;; game_map_mark_visited
;;
;;  Sets the just-left node's grid entry to NODE_VISITED (data only —
;;  does NOT draw; see game_map_confirm_move's comment above for why).
;;  Modified: AF, BC, DE, HL
;;
game_map_mark_visited::
    ld a, (game_map_cursor_step)
    ld (gmr_step), a
    ld a, (game_map_cursor_branch)
    ld (gmr_branch), a
    call gmr_grid_index
    ld hl, #game_map_grid
    ld e, a
    ld d, #0
    add hl, de
    ld (hl), #NODE_VISITED
    ret

;;-----------------------------------------------------------------
;;
;; game_map_key_actions
;;
;;  Table for sys_input_generic_update (sys/input.s, ported from model01) —
;;  Left/Right cycle the selected candidate. Space used to confirm/advance
;;  here too, but per user direction it now transitions straight to combat
;;  (game/app.s owns that, not the map) — game_map_confirm_move is unused
;;  by any key now but kept for when the map->combat trip needs to actually
;;  land the cursor on the chosen node.
;;
game_map_key_actions:
    .dw Key_CursorLeft,  game_map_cursor_prev
    .dw Key_CursorRight, game_map_cursor_next
    .dw 0

;; game_map_update
;;
;;  Dispatches via sys_input_generic_update. One action per key press (waits
;;  for full release before accepting the next), same as before —
;;  sys_input_generic_update itself has no debounce, that's ours. Space is
;;  NOT handled here (see game_map_key_actions) — game/app.s reads it
;;  directly to decide when to switch to the combat view.
;;  Modified: AF, BC, DE, HL, IX, IY
;;
game_map_update::
    ld hl, #Key_I
    call cpct_isKeyPressed_asm
    or a
    jr z, gmu_no_inventory
    call game_inventory_open
    ret
gmu_no_inventory:
    ld a, (game_map_input_locked)
    or a
    jr z, gmu_check
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    ret nz
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    ret nz
    xor a
    ld (game_map_input_locked), a
    ret
gmu_check:
    ld a, (game_map_candidate_count)
    or a
    ret z                           ;; boss reached: nothing to do yet (game/combat.s not built)

    ld iy, #game_map_key_actions
    call sys_input_generic_update

    ;; lock if either key is still held, so a fired action doesn't repeat
    ;; next frame — mirrors the pre-dispatch check above
    ld hl, #Key_CursorLeft
    call cpct_isKeyPressed_asm
    or a
    jr nz, gmu_lock
    ld hl, #Key_CursorRight
    call cpct_isKeyPressed_asm
    or a
    ret z
gmu_lock:
    ld a, #1
    ld (game_map_input_locked), a
    ret
