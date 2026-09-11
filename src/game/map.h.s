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
;;  game/map.h.s — level map screen (node graph)
;;
;;  Adapted from DeckHero's src/man/map.s (grid + per-branch connection bitmask
;;  + candidate highlighting), NOT from model01's room_connections (that table
;;  is for whole-map north/south/east/west platformer transitions — a different
;;  concept from a branching node graph; TECH.md's original reference to it was
;;  a mistake, corrected here).
;;
;;  Grid: MAP_STEPS progression steps x MAP_BRANCHES parallel paths. Fixed graph
;;  shape (DESIGN.md): steps 0..MAP_STEPS-2 always have all MAP_BRANCHES nodes
;;  active; the last step is the single boss node (branch 0 only). Node TYPE is
;;  generated at runtime (see game/map.s).
;;
;;  On screen, step drives Y (step 0 at the BOTTOM, boss at the TOP — matches
;;  DeckHero's src/man/map.s orientation) and branch drives X (columns). See
;;  game_map_calc_xy.
;;
;;  Per user direction: the GRAPH (game_map_conn) is a fixed, hand-authored
;;  table — not generated at runtime. Only the node TYPE is procedural
;;  (game_map_generate_type). This matches DeckHero's own map_nodes_connection
;;  table more closely than the original draft (which generated connections
;;  too); see game_map_conn in map.s for the actual bit layout.
;;
;;  Simplifications versus the full rule set in DESIGN.md (documented, not
;;  silently dropped):
;;   - Always MAP_BRANCHES active starting nodes (DESIGN.md said "3-4"; grid
;;     size increased to 5 branches x 7 steps per user direction).
;;   - "Mercado y cofre no consecutivos" is approximated per-branch-index
;;     (skip repeating market/chest at the same branch across adjacent steps),
;;     not full path-history tracking — revisit once real playtesting data
;;     exists.
;;==============================================================================

MAP_STEPS    = 7   ;; rows, step 0 (bottom) to MAP_STEPS-1 (boss, top)
MAP_BRANCHES = 5   ;; parallel paths per step (boss step only uses branch 0)

;; Room types match the actual nodes.png frame order (8 frames, user-authored):
;; 0=normal enemy, 1=elite, 2=market, 3=rest, 4=event/enigma, 5=chest, 6=boss,
;; 7=visited-path marker (not a room type — see below).
NODE_COMBAT = 0
NODE_ELITE  = 1
NODE_MARKET = 2
NODE_REST   = 3
NODE_EVENT  = 4
NODE_CHEST  = 5
NODE_BOSS   = 8   ;; logical id only — no room-type icon of its own, see NODE_BOSS_ICON below
NODE_VISITED = 7  ;; the footprint icon IS its own logical type here (no override
                   ;; needed like NODE_BOSS) — a cell becomes this once the fight
                   ;; there is won, see game_map_mark_visited
NODE_EMPTY  = 0xff

MAP_COL_SPACING = 12   ;; bytes between branch columns on screen (icon 6B + gap)
MAP_ROW_SPACING = 24   ;; pixels between step rows on screen (icon 12px + gap)
MAP_X_OFFSET = 12              ;; bytes — centres a 5-column grid on screen
MAP_Y_OFFSET = 28               ;; pixels — top of the topmost (boss) row.
                                  ;; The map screen now also draws the topbar
                                  ;; (game_map_render_all, gold/level/step/
                                  ;; deck — reused from combat.s, same as
                                  ;; rest.s/node_placeholder.s), which
                                  ;; occupies roughly y=2..11 — this centres
                                  ;; the MAP_STEPS*MAP_ROW_SPACING+S_NODES_
                                  ;; HEIGHT=156px-tall grid in the ~188px
                                  ;; left below it (was 16, plain screen
                                  ;; centring, before the topbar existed here)

S_NODES_WIDTH  = 6   ;; bytes (12px, mode 0)
S_NODES_HEIGHT = 12  ;; px

;; nodes.png sprite sheet lives in extra-RAM bank 1 (NODES.BIN, seeded by
;; sys_loader_seed_banks). game_map_render_node copies the one needed 72-byte
;; frame out into the resident _nodes_buf before blitting it.
NODES_BANK          = 1
NODES_BANK_OFF      = 0x2000   ;; in-bank offset -> banking window 0x6000
S_NODES_FRAME_BYTES = 72       ;; S_NODES_WIDTH(6) * S_NODES_HEIGHT(12)

;; nodes_7 (the "footprint" sprite) is reserved for marking the visited path,
;; same as DeckHero's man_map_draw_game_path — NOT used as a room-type icon.
;; nodes_6 is the dedicated boss sprite. NODE_BOSS (the logical type id, 8) is
;; deliberately not the same number as this icon index — keeps "is this a
;; boss" checks from being confused with "which sprite".
NODE_BOSS_ICON = 6

;; The boss is the only node in its row, but its stored branch is always 0
;; (see game_map_conn's last row, all bits converge to bit0). Rendered and
;; connected-to at this branch position instead, purely visually, so it sits
;; centred over the grid rather than flush left (user feedback).
BOSS_CENTER_BRANCH = MAP_BRANCHES/2

;;------------------------------------------------------------------------------
;; Public variables
;;------------------------------------------------------------------------------
;; game_map_grid[MAP_STEPS*MAP_BRANCHES]  — node type per (step,branch), NODE_EMPTY if unused
;; game_map_conn[(MAP_STEPS-1)*MAP_BRANCHES] — bitmask of connected branches in step+1
;; game_map_cursor_step, game_map_cursor_branch — current cursor position

;;------------------------------------------------------------------------------
;; Public routines
;;------------------------------------------------------------------------------
;; game_map_init
;;   Generates a fresh graph (types + connections) into game_map_grid/game_map_conn
;;   and resets the cursor to step 0.
;;   Modified: AF, BC, DE, HL

;; game_map_update
;;   Reads input, moves the cursor between connected nodes, redraws. Called once
;;   per frame from game_app_update while the map screen is active.
;;   Modified: AF, BC, DE, HL, IX, IY

;; game_map_confirm_move
;;   Already existed (used to be bound to Space here — now game/app.s calls
;;   it directly on a won fight, see CLAUDE.md's map<->combat notes). Moves
;;   the cursor onto game_map_candidates[game_map_candidate_sel].
;;   Modified: AF, BC, DE, HL

;; game_map_get_target_type
;;   Output: A = game_map_grid's node type at the currently-selected candidate
;;   (what game_map_confirm_move would land on right now) — NODE_COMBAT if
;;   there are no candidates (shouldn't happen when this is called). Read by
;;   game/app.s right before starting a fight, to pick the right enemy.
;;   Modified: AF, DE, HL

;; game_map_mark_visited
;;   Sets game_map_grid at the CURRENT cursor position to NODE_VISITED and
;;   redraws just that node. Call after game_map_confirm_move (so the cursor
;;   already points at the node that was just won) — see game/app.s.
;;   Modified: AF, BC, DE, HL
