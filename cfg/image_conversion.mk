##-----------------------------LICENSE NOTICE------------------------------------
##  This file is part of CPCtelera: An Amstrad CPC Game Engine 
##  Copyright (C) 2018 ronaldo / Fremos / Cheesetea / ByteRealms (@FranGallegoBR)
##
##  This program is free software: you can redistribute it and/or modify
##  it under the terms of the GNU Lesser General Public License as published by
##  the Free Software Foundation, either version 3 of the License, or
##  (at your option) any later version.
##
##  This program is distributed in the hope that it will be useful,
##  but WITHOUT ANY WARRANTY; without even the implied warranty of
##  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
##  GNU Lesser General Public License for more details.
##
##  You should have received a copy of the GNU Lesser General Public License
##  along with this program.  If not, see <http://www.gnu.org/licenses/>.
##------------------------------------------------------------------------------
############################################################################
##                        CPCTELERA ENGINE                                ##
##                 Automatic image conversion file                        ##
##------------------------------------------------------------------------##
## This file is intended for users to automate image conversion from JPG, ##
## PNG, GIF, etc. into C-arrays.                                          ##
############################################################################

##
## NEW MACROS
##

## 16 colours palette
#PALETTE=0 1 2 3 6 9 11 12 13 15 16 18 20 24 25 26

## Default values
#$(eval $(call IMG2SP, SET_MODE        , 0                  ))  { 0, 1, 2 }
#$(eval $(call IMG2SP, SET_MASK        , none               ))  { interlaced, none }
#$(eval $(call IMG2SP, SET_FOLDER      , src/               ))
#$(eval $(call IMG2SP, SET_EXTRAPAR    ,                    ))
#$(eval $(call IMG2SP, SET_IMG_FORMAT  , sprites            ))	{ sprites, zgtiles, screen }
#$(eval $(call IMG2SP, SET_OUTPUT      , c                  ))  { bin, c }
#$(eval $(call IMG2SP, SET_PALETTE_FW  , $(PALETTE)         ))
#$(eval $(call IMG2SP, CONVERT_PALETTE , $(PALETTE), g_palette ))
#$(eval $(call IMG2SP, CONVERT         , img.png , w, h, array, palette, tileset))

## Palette conversion
## Pen  Nombre          HW    FW
## 0    Black           0x54  0
## 1    White           0x40  13
## 2    Bright Blue     0x55  2
## 3    Red             0x5C  3
## 4    Bright Red      0x4C  6
## 5    Orange          0x4E  15
## 6    Magenta         0x58  4
## 7    Pink            0x47  16
## 8    Bright Yellow   0x4A  24
## 9    Yellow          0x5E  12
## 10   Green           0x56  9
## 11   Bright Green    0x52  18
## 12   Bright Cyan     0x53  20
## 13   Sky Blue        0x57  11
## 14   Blue            0x44  1
## 15   Bright White    0x4B  26
	
PALETTE0=0 13 2 3 6 15 4 16 24 12 9 18 20 11 1 26

$(eval $(call IMG2SP, SET_MODE        , 0                  ))
$(eval $(call IMG2SP, SET_FOLDER      , src/assets/sprites  ))
$(eval $(call IMG2SP, SET_IMG_FORMAT  , sprites            ))
$(eval $(call IMG2SP, SET_OUTPUT      , c                  ))
$(eval $(call IMG2SP, SET_PALETTE_FW  , $(PALETTE0)         ))
$(eval $(call IMG2SP, CONVERT_PALETTE , $(PALETTE0), g_palette0 ))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/font_chars_0.png , 4, 459, s_font_0, ,))
## 459 = 51 frames * 9px (was 432/48). Frames 48/49/50 are dedicated '/'/
## '-'/'>' glyphs, appended the same way ':' was (see sys/text.s's draw_
## string_2): all three (ASCII 47, 45, 62) used to fall through into the
## digit/letter index formulas instead of their own glyph (same collision
## class as the documented ':' gotcha in CLAUDE.md — ';'/'<'/'='/'>' were
## already flagged there as "aliased to digits and unusable, same fix
## pattern if any of those are ever needed"; '>' just became needed).
## Real bug, user-reported: game/rest.s's "LIFE: n -> m" heal message
## rendered garbage in place of both '-' and '>'.
$(eval $(call IMG2SP, CONVERT         , assets/sprites/small_numbers.png , 4, 5, s_small_numbers, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/arrow.png , 14, 17, s_arrow, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/topbar_icons.png , 6, 8, s_topbar_icons, ,))
## potions.png: THROWAWAY placeholder (8 solid-colour 12x16px frames) for a
## live size/position spike, per user request — not the real art yet.
## Small enough (768B mode0) to stay resident C-array like topbar_icons,
## no banking needed even for the real art unless it grows a lot.
$(eval $(call IMG2SP, CONVERT         , assets/sprites/potions.png , 12, 16, s_potions, ,))
## SET_OUTPUT bin below applies to cards/nodes/player/small_icons/enemies too
## (all 5 are seeded into 128K banks by src/sys/loader.s at boot, not ZX7B-
## packed — see sl_payload_table), not just rest/market. rest.png / market.png
## specifically: emitted as raw .bin (both frames concatenated) + .h/.h.s
## offset constants, NOT C arrays. cfg/compression.mk then ZX7B-packs each
## .bin (market_pack, rest_pack); the games unpack at runtime into
## _zx7_scratch (see src/sys/compression.h.s). Saves ~1.4KB of load image.
$(eval $(call IMG2SP, SET_OUTPUT      , bin                ))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/cards.png , 16, 42, s_cards, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/nodes.png , 12, 12, s_nodes, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/player.png , 16, 40, s_player, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/small_icons.png , 8, 10, s_small_icons, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/rest.png , 34, 27, s_rest, ,))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/market.png , 26, 33, s_market, ,))
## enemies.png: full 25-frame sheet -> one .bin (frames 00..24, 320B each),
## seeded whole into 128K bank 1 at boot (src/sys/loader.s's sl_payload_table,
## ENEMIES_BANK_OFF). combat.s's gc_unpack_enemy copies just the 1-2 on-screen
## frames per fight into gc_enemy_gfx via sys_mem_copy_from_bank — no per-frame
## ZX7B slicing/packing any more (that pipeline was removed in Task 9).
## The other 17 frames aren't linked at all until level progression exists.
$(eval $(call IMG2SP, CONVERT         , assets/sprites/enemies.png , 16, 40, s_enemies, ,))

## combat-tileset.png: 15 tiles, 8x8px each (mode 0 = 4 bytes x 8 rows), for
## the combat screen's background (assets/maps/combat.tmx, see
## tilemap_conversion.mk). zgtiles format (-z -g: zig-zag pixel order +
## Gray-code row order) is what CPCtelera's easytilemaps 4x8_ag functions
## require — plain "sprites" format tiles would draw as garbage. -of bin
## (already set above) + no tileset-pointer-array (6th CONVERT param left
## empty) is required too: easytilemaps needs one FLAT array of consecutive
## 32-byte tiles, and only a raw .bin guarantees that layout — separate C
## arrays (one per tile) have no guaranteed relative ordering from the
## linker. Seeded into 128K bank 0 by src/sys/loader.s (free space there),
## copied to a resident buffer at boot — see sl_payload_table.
$(eval $(call IMG2SP, SET_FOLDER      , src/assets/maps    ))
$(eval $(call IMG2SP, SET_IMG_FORMAT  , zgtiles            ))
$(eval $(call IMG2SP, CONVERT         , assets/maps/combat-tileset.png , 8, 8, s_combat_tileset, ,))
$(eval $(call IMG2SP, SET_IMG_FORMAT  , sprites            ))
$(eval $(call IMG2SP, SET_FOLDER      , src/assets/sprites  ))

## menu02.png: main-menu background, 160x199px (near full screen). "screen"
## format (-scr) lays bytes out in real CPC VRAM interlace order, so the
## decompressed data can be dropped straight at 0xC000 with no reformatting
## — img2tileset pads the missing 1px row itself, output is exactly 16384B
## (one full screen bank). ZX7B-packed (cfg/compression.mk's menu_bg_pack)
## like rest/market: 16384 -> ~3.6KB. game/menu.s unpacks it directly onto
## the screen (sys/compression.s's sys_compression_unpack_screen), not into
## _scratch_buf like the sprite packs — a full screen is already consecutive
## VRAM bytes, no intermediate buffer needed.
$(eval $(call IMG2SP, SET_IMG_FORMAT  , screen             ))
$(eval $(call IMG2SP, CONVERT         , assets/sprites/menu02.png , 160, 199, s_menu02, ,))
$(eval $(call IMG2SP, SET_IMG_FORMAT  , sprites            ))

## Reused as-is from DeckHero (see /config/workspace/DeckHero/assets/nodes.png):
## nodes 0-4 = room-type icons, node 5 = boss icon (DeckTower repurposes it — DeckHero
## used it as a path-marker breadcrumb, which DeckTower's map screen doesn't draw yet).
## (DeckHero's pipes.png was also reused at one point but was never actually drawn by
## DeckTower's map screen — connectors are drawn boxes instead — and was deleted
## outright in Task 8, along with its CONVERT line here.)
##
## cards.png (user-authored placeholders): 29 frames, 16x42px each (last row is a
## 1px shadow line), order matches game/cards_data.s's ids exactly — 0-2 = starter
## deck (Slash/Guard/Charge), 3-16 = common, 17-24 = uncommon, 25-27 = rare (see
## design/cards.md's approved 25-card pool), frame 28 unused/spare. Frame index ==
## card id directly — no translation table needed (see gc_card_sprite_frame's
## removal note in cards_data.s).
##
## rest.png (user-authored, 2 frames, 38x31px each): frame 0 = heal icon, frame 1 =
## card-upgrade icon, shown below each REST_STATE_CHOICE option (game/rest.s).
##
## market.png (user-authored, 2 frames, 32x41px each): frame 0 = exit/leave icon
## (reused below REWARD screen's SKIP option too, game/reward.s), frame 1 = remove
## card icon, shown below the MARKET_STATE_BROWSE screen's LEAVE/REMOVE CARD options
## (game/market.s).
##
## No more sprites yet — add further IMG2SP eval calls here as enemies get art.
## See design/enemies.md for the remaining catalog to draw.


##
## OLD MACROS (For compatibility)
##

## Example firmware palette definition as variable in cpct_img2tileset format

# PALETTE={0 1 3 4 7 9 10 12 13 16 19 20 21 24 25 26}

## AUTOMATED IMAGE CONVERSION EXAMPLE (Uncomment EVAL line to use)
##
##    This example would convert img/example.png into src/example.{c|h} files.
##    A C-array called pre_example[24*12*2] would be generated with the definition
##    of the image example.png in mode 0 screen pixel format, with interlaced mask.
##    The palette used for conversion is given through the PALETTE variable and
##    a pre_palette[16] array will be generated with the 16 palette colours as 
##	  hardware colour values.

#$(eval $(call IMG2SPRITES,img/example.png,0,pre,24,12,$(PALETTE),mask,src/,hwpalette))



############################################################################
##              DETAILED INSTRUCTIONS AND PARAMETERS                      ##
##------------------------------------------------------------------------##
##                                                                        ##
## Macro used for conversion is IMG2SPRITES, which has up to 9 parameters:##
##  (1): Image file to be converted into C sprite (PNG, JPG, GIF, etc)    ##
##  (2): Graphics mode (0,1,2) for the generated C sprite                 ##
##  (3): Prefix to add to all C-identifiers generated                     ##
##  (4): Width in pixels of each sprite/tile/etc that will be generated   ##
##  (5): Height in pixels of each sprite/tile/etc that will be generated  ##
##  (6): Firmware palette used to convert the image file into C values    ##
##  (7): (mask / tileset / zgtiles)                                       ##
##     - "mask":    generate interlaced mask for all sprites converted    ##
##     - "tileset": generate a tileset array with pointers to all sprites ##
##     - "zgtiles": generate tiles/sprites in Zig-Zag pixel order and     ##
##                  Gray Code row order                                   ##
##  (8): Output subfolder for generated .C/.H files (in project folder)   ##
##  (9): (hwpalette)                                                      ##
##     - "hwpalette": output palette array with hardware colour values    ##
## (10): Aditional options (you can use this to pass aditional modifiers  ##
##       to cpct_img2tileset)                                             ##
##                                                                        ##
## Macro is used in this way (one line for each image to be converted):   ##
##  $(eval $(call IMG2SPRITES,(1),(2),(3),(4),(5),(6),(7),(8),(9), (10))) ##
##                                                                        ##
## Important:                                                             ##
##  * Do NOT separate macro parameters with spaces, blanks or other chars.##
##    ANY character you put into a macro parameter will be passed to the  ##
##    macro. Therefore ...,src/sprites,... will represent "src/sprites"   ##
##    folder, whereas ...,  src/sprites,... means "  src/sprites" folder. ##
##                                                                        ##
##  * You can omit parameters but leaving them empty. Therefore, if you   ##
##  wanted to specify an output folder but do not want your sprites to    ##
##  have mask and/or tileset, you may omit parameter (7) leaving it empty ##
##     $(eval $(call IMG2SPRITES,imgs/1.png,0,g,4,8,$(PAL),,src/))        ##
############################################################################
