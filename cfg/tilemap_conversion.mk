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
## This file is intended for users to automate tilemap conversion from    ##
## original files (like Tiled .tmx) into C-arrays.                        ##
############################################################################

##
## NEW MACROS
##

# Default values
#$(eval $(call TMX2DATA, SET_ASMVARPREFIX, yes       ))   { yes, no      }
#$(eval $(call TMX2DATA, SET_USEMACROS   , yes       ))   { yes, no      }
#$(eval $(call TMX2DATA, SET_OUTPUTS     , h c       ))   { bin hs h s c }
#$(eval $(call TMX2DATA, SET_BASE        , dec       ))   { dec hex bin }
#$(eval $(call TMX2DATA, SET_BITSPERITEM , 8         ))   { 1, 2, 4, 6, 8 }
#$(eval $(call TMX2DATA, SET_FOLDER      , src/      )) 
#$(eval $(call TMX2DATA, SET_EXTRAPAR    ,           ))	
# Conversion 
#$(eval $(call TMX2DATA, CONVERT, tmxfile, array )) 


##
## OLD MACROS (For compatibility)
##

## TILEMAP CONVERSION EXAMPLES (Uncomment EVAL lines to use)
##

## Convert img/tilemap.tmx to src/tilemap.c and src/tilemap.h
##		This file contains a tilemap created with Tiled that uses tiles
## in img/tiles.png. This macro will convert the tilemap into a C-array
## named g_tilemap, containing all the IDs of the tiles that are located 
## at each given location of the C-array. 
##

#$(eval $(call TMX2C,img/tilemap.tmx,g_tilemap,src/,4))

## Room tilemaps are validated, compressed and packed by cfg/compression.mk
## through tools/content_builder.py. Keep this file for non-room tilemaps.

## Combat screen background (assets/maps/combat.tmx, 20x25 tiles = 160x200px
## = the whole mode-0 screen — drawn via CPCtelera's easytilemaps 4x8_ag
## functions, see game/combat.s). cpct_tmx2csv reindexes tile ids to base 0
## automatically (tmx firstgid=1), matching the tileset array's own 0-based
## indices (assets/maps/combat-tileset.png, converted in
## cfg/image_conversion.mk). Kept resident (500 B, plain C array) — unlike
## the tileset, this tool has no bin/flat output, and it's not a multi-tile
## contiguity concern like the tileset is, so there's no reason to route it
## through a bank.
$(eval $(call TMX2C,assets/maps/combat.tmx,g_combat_tilemap,src/assets/maps,,))

## Generic screen background (assets/maps/generic.tmx) — every non-combat
## node screen (map, market, rest, event, chest, reward), see game/ui.s's
## game_draw_generic_background. Same 20x25 dimensions and same tileset
## (assets/maps/combat-tileset.png) as combat.tmx — no new tileset
## conversion needed, but each draw DOES reconfigure easytilemaps for
## these dimensions first (gc_set_tilemap_20x25, game/combat.s): another
## screen may have left a different view configured (band.tmx below).
$(eval $(call TMX2C,assets/maps/generic.tmx,g_generic_tilemap,src/assets/maps,,))

## Reward-screen band (assets/maps/band.tmx, 20x1 tiles = one 8px-tall row
## spanning the full screen width) — drawn by game/reward.s AFTER the
## generic background, at y=176. Same shared tileset as combat.tmx/
## generic.tmx; a different view config though (gc_set_tilemap_band,
## game/combat.s — 20x1 instead of 20x25), reconfigured fresh before the
## draw for the same reason generic.tmx's draw does.
$(eval $(call TMX2C,assets/maps/band.tmx,g_band_tilemap,src/assets/maps,,))

## Convert img/level0b.tmx to src/levels/level0b.c and src/levels/level0b.h
##		This file contains another tilemap created with Tiled. This macro 
## will convert the tilemap into a C bitarray of 4-bits per item. The array
## will be named g_level0_4bit. For each tile ID included into the final 
## bitarray, only 4 bits will be used. Therefore, each byte of the array 
## will contain 2 tile IDs.
##

#$(eval $(call TMX2C,img/level0b.tmx,g_level0_4bit,src/levels/,4))




############################################################################
##              DETAILED INSTRUCTIONS AND PARAMETERS                      ##
##------------------------------------------------------------------------##
##                                                                        ##
## Macro used for conversion is TMX2C, which has up to 4 parameters:      ##
##  (1): TMX file to be converted to C array                              ##
##  (2): C identifier for the generated C array                           ##
##  (3): Output folder for C and H files generated (Default same folder)  ##
##  (4): Bits per item (1,2,4 or 6 to codify tilemap into a bitarray).    ##
##       Blanck for normal integer tilemap array (8 bits per item)        ##
##  (5): Aditional options (aditional modifiers for cpct_tmx2csv)         ##
##                                                                        ##
## Macro is used in this way (one line for each image to be converted):   ##
##  $(eval $(call TMX2C,(1),(2),(3),(4),(5)))                             ##
##                                                                        ##
## Important:                                                             ##
##  * Do NOT separate macro parameters with spaces, blanks or other chars.##
##    ANY character you put into a macro parameter will be passed to the  ##
##    macro. Therefore ...,src/sprites,... will represent "src/sprites"   ##
##    folder, whereas ...,  src/sprites,... means "  src/sprites" folder. ##
##  * You can omit parameters by leaving them empty.                      ##
##  * Parameters (4) and (5) are optional and generally not required.     ##
############################################################################
