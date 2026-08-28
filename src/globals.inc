;; Central declaration registry for every external project and CPCtelera symbol.
;; Keep each symbol exactly once so duplicate declarations are easy to audit.
;; Pattern reused from model01/src/globals.inc — see /config/workspace/model01/CLAUDE.md.
.include "config.h.s"

;; CPCtelera engine
.globl cpct_disableFirmware_asm
.globl cpct_setInterruptHandler_asm
.globl cpct_scanKeyboard_if_asm
.globl cpct_waitVSYNC_asm
.globl cpct_waitVSYNCStart_asm
.globl cpct_setVideoMode_asm
.globl cpct_setPalette_asm
.globl cpct_drawSolidBox_asm
.globl cpct_getRandom_mxor_u8_asm
.globl cpct_setSeed_mxor_asm
.globl cpct_getScreenPtr_asm
.globl cpct_drawSprite_asm
.globl cpct_isKeyPressed_asm
.globl cpct_isAnyKeyPressed_asm
.globl cpct_drawSpriteMaskedAlignedTable_asm
.globl cpct_px2byteM0_asm
.globl cpct_pens2pixelPatternPairM0_asm
.globl cpct_getScreenToSprite_asm
.globl cpct_zx7b_decrunch_s_asm
.globl _cpct_keyboardStatusBuffer

;; main.s
.globl transparency_table

;; sys/util.s
.globl string_buffer
.globl sys_util_h_times_e
.globl sys_util_hl_div_c
.globl sys_util_BCD_GetEnd
.globl sys_util_BCD_Add
.globl sys_util_BCD_Compare
.globl sys_util_get_random_number
.globl sys_util_seed_random
.globl sys_util_delay
.globl sys_util_fadeOut
.globl sys_util_fadeIn
.globl sys_util_temblor
.globl sys_util_count_set_bits

;; sys/system.s
.globl nInterrupt
.globl sys_system_disable_firmware

;; sys/compression.s
.globl sys_compression_decrunch_sprite

;; sys/mem.s
.globl sys_mem_is_128k
.globl sys_mem_init
.globl sys_mem_detect
.globl sys_mem_copy_from_bank
.globl sys_mem_copy_to_bank
.globl sys_mem_bank_in
.globl sys_mem_bank_out

;; sys/array.s
.globl sys_array_init
.globl sys_array_create_element
.globl sys_array_create_reusable_element
.globl sys_array_get_element
.globl sys_array_remove_element
.globl sys_array_get_random_element
.globl sys_array_get_address_from_pointer
.globl sys_array_move_all_elements
.globl sys_array_execute_each
.globl sys_array_execute_each_ix_matching
.globl sys_array_execute_each_iy_matching

;; sys/bytecode.s
.globl sys_bytecode_run
.globl sys_bytecode_step
.globl sys_bytecode_last_damage
.globl sys_bytecode_exhaust
.globl sys_bytecode_pending_draw

;; sys/input.s
.globl sys_input_generic_update

;; sys/render.s
.globl sys_render_clear_front_buffer
.globl sys_render_draw_box
.globl sys_render_draw_box_xor
.globl sys_render_pen_solid_byte
.globl sys_render_drawSpriteMaskedAlignedColorizeM0_asm

;; sys/messages.s
.globl sys_messages_init
.globl sys_messages_show
.globl sys_messages_close

;; sys/text.s
.globl aux_txt
.globl sys_text_init
.globl sys_text_str_length
.globl sys_text_str_copy
.globl sys_text_str_cmp
.globl sys_text_draw_char
.globl sys_text_draw_string
.globl sys_text_draw_small_char_number
.globl sys_text_draw_big_char_number
.globl _char_buffer

;; game/map.s
.globl game_map_grid
.globl game_map_conn
.globl game_map_cursor_step
.globl game_map_cursor_branch
.globl game_map_started
.globl game_map_candidates
.globl game_map_candidate_count
.globl game_map_candidate_sel
.globl game_map_generate_type
.globl game_map_init
.globl game_map_build_candidates
.globl game_map_get_screen_ptr
.globl game_map_render_node
.globl game_map_render_connectors
.globl game_map_draw_selection
.globl game_map_render_all
.globl game_map_cursor_next
.globl game_map_cursor_prev
.globl game_map_confirm_move
.globl game_map_update
.globl game_map_mark_visited
.globl game_map_get_target_type

;; assets (sprites, generated from assets/*.png by cfg/image_conversion.mk)
.globl _s_nodes_0
.globl _s_pipes_0
.globl _s_font_0
.globl _g_palette0

;; game/combat.s
.globl pc_state
.globl ec_state
.globl combat_enemy_count
.globl combat_hand
.globl combat_hand_count
.globl combat_hand_sel
.globl game_combat_init
.globl game_combat_render_hand
.globl gc_draw_card
.globl game_combat_draw_desc
.globl game_combat_hand_update
.globl game_combat_hand_prev
.globl game_combat_hand_next
.globl game_combat_draw_hud
.globl game_combat_play_selected
.globl game_combat_draw_actors
.globl game_combat_end_turn
.globl combat_over
.globl combat_encounter_type
.globl game_combat_draw_piles
.globl game_combat_draw_endturn_hint
.globl game_combat_draw_intention
.globl game_combat_draw_target_arrow
.globl game_combat_draw_topbar
;; card data (game/cards_data.s)
.globl gc_card_desc
.globl gc_card_cost
.globl gc_card_bytecode
.globl gc_card_desc_num_offset
.globl gc_num2asc
.globl gc_word2asc
.globl gc_draw_card_desc
.globl gc_desc_rest_ptr
.globl gc_desc_name_len
.globl gc_desc_upgraded
.globl gc_erase_row
.globl gc_hit_anim_tick
.globl gc_show_banner
.globl gc_turn_s_player
.globl game_combat_cancel_targeting
.globl combat_target_sel
.globl combat_targeting
.globl combat_deck
.globl combat_deck_count
.globl combat_discard
.globl combat_discard_count
.globl combat_exhaust
.globl combat_exhaust_count

;; assets (cards)
.globl _s_cards_00

;; assets (rest — 0=heal icon, 1=card-upgrade icon)
.globl _s_rest_0
.globl _s_rest_1

;; assets (market — 0=exit/leave icon (also used by reward.s's SKIP), 1=remove-card icon)
.globl _s_market_0
.globl _s_market_1

;; assets (actors)
.globl _s_player_0
.globl _s_enemies_00

;; assets (HUD)
.globl _s_small_numbers_00
.globl _s_small_icons_00
.globl _s_arrow
.globl _s_topbar_icons_0

;; game/run.s
.globl run_gold
.globl run_level
.globl run_deck
.globl run_deck_count
.globl run_market_removes
.globl game_run_init_new
.globl game_run_add_gold
.globl game_run_add_card
.globl game_run_remove_card
.globl game_run_copy_deck_to_combat

;; game/enemies_data.s
.globl gc_enemy_life
.globl gc_enemy_pattern_len
.globl gc_enemy_pattern_table

;; game/reward.s
.globl game_reward_start
.globl game_reward_update
.globl game_reward_draw_selection
.globl game_reward_draw_desc
.globl reward_sel

;; game/rest.s
.globl game_rest_start
.globl game_rest_update

;; game/event.s
.globl game_event_start
.globl game_event_update

;; game/chest.s
.globl game_chest_start
.globl game_chest_update

;; game/market.s
.globl game_market_start
.globl game_market_update

;; game/app.s
.globl game_app_init
.globl game_app_update
.globl _app_state
.globl _app_space_locked

;; _main (entry point)
.globl _main
