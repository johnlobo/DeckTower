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
##                 Automatic compression utilities                        ##
##------------------------------------------------------------------------##
## This file is intended for users to automate the generation of          ##
## compressed files and their inclusion in users' projects.               ##
############################################################################

## COMPRESSION EXAMPLE (Uncomment lines to use)
##

## First 3 calls to ADD2PACK add enemy, hero and background
## graphics (previously converted to binary data) into the 
## compressed group 'mygraphics'. After that, call to PACKZX7B
## compresses all the data and generates an array with the result
## that is placed in src/mygraphics.c & src/mygraphics.h, ready
## to be included and used by other modules.
##
#$(eval $(call ADD2PACK,mygraphics,gfx/enemy.bin))
#$(eval $(call ADD2PACK,mygraphics,gfx/hero.bin))
#$(eval $(call ADD2PACK,mygraphics,gfx/background.bin))
#$(eval $(call PACKZX7B,mygraphics,src/))

## Menu-icon sprites, ZX7B-compressed (see src/sys/compression.h.s).
## Each .bin (from cfg/image_conversion.mk's SET_OUTPUT bin) holds both
## frames of one screen; PACKZX7B emits _market_pack / _rest_pack arrays
## plus _<name>_pack_end (last compressed byte) into src/assets/sprites/.
$(eval $(call ADD2PACK,market_pack,src/assets/sprites/market.bin))
$(eval $(call PACKZX7B,market_pack,src/assets/sprites/))
$(eval $(call ADD2PACK,rest_pack,src/assets/sprites/rest.bin))
$(eval $(call PACKZX7B,rest_pack,src/assets/sprites/))

## Enemy sprites, ZX7B-packed ONE FRAME AT A TIME so combat only needs a
## small RAM buffer (gc_enemy_gfx, room for the 2-3 enemies on screen),
## never the whole roster. enemies.bin is 25 contiguous 320-byte frames;
## slice each wanted frame off and pack it individually. combat.s's
## gc_enemy_pack_end_tbl indexes the _enemy_<id>_pack_end symbols by
## enemy id. Add ids 8-24 here when levels 2/3 land.
## Slices go under obj/ (NOT src/) on purpose: any *.bin under src/ that
## isn't an img2sp IMGBINFILE gets auto-converted to a C array and linked
## by the BIN2C step — which would drop the raw 320-byte frames straight
## back into the load image, defeating the packing.
ENEMY_L1_IDS := 0 1 2 3 4 5 6 7
obj/enemy_slices/enemy_%.bin: src/assets/sprites/enemies.bin
	@mkdir -p $(@D)
	@dd if=$< of=$@ bs=320 skip=$* count=1 2>/dev/null
$(foreach n,$(ENEMY_L1_IDS),$(eval $(call ADD2PACK,enemy_$(n)_pack,obj/enemy_slices/enemy_$(n).bin)) $(eval $(call PACKZX7B,enemy_$(n)_pack,src/assets/sprites/)))




############################################################################
##              DETAILED INSTRUCTIONS AND PARAMETERS                      ##
##------------------------------------------------------------------------##
##                                                                        ##
## Macros used for compression are ADD2PACK and PACKZX7B:                 ##
##                                                                        ##
##	ADD2PACK: Adds files to packed (compressed) groups. Each call to this ##
##  		  macro will add a file to a named compressed group.          ##
##  PACKZX7B: Compresses all files in a group into a single binary and    ##
##            generates a C-array and a header to comfortably use it from ##
##            inside your code.                                           ##
##                                                                        ##
##------------------------------------------------------------------------##
##                                                                        ##
##  $(eval $(call ADD2PACK,<packname>,<file>))                            ##
##                                                                        ##
##		Sequentially adds <file> to compressed group <packname>. Each     ##
## call to this macro adds a new <file> after the latest one added.       ##
## packname could be any valid C identifier.                              ##
##                                                                        ##
##  Parameters:                                                           ##
##  (packname): Name of the compressed group where the file will be added ##
##  (file)    : File to be added at the end of the compressed group       ##
##                                                                        ##
##------------------------------------------------------------------------##
##                                                                        ##
##  $(eval $(call PACKZX7B,<packname>,<dest_path>))                       ##
##                                                                        ##
##		Compresses all files in the <packname> group using ZX7B algorithm ##
## and generates 2 files: <packname>.c and <packname>.h that contain a    ##
## C-array with the compressed data and a header file for declarations.   ##
## Generated files are moved to the folder <dest_path>.                   ##
##                                                                        ##
##  Parameters:                                                           ##
##  (packname) : Name of the compressed group to use for packing          ##
##  (dest_path): Destination path for generated output files              ##
##                                                                        ##
############################################################################
##                                                                        ##
## Important:                                                             ##
##  * Do NOT separate macro parameters with spaces, blanks or other chars.##
##    ANY character you put into a macro parameter will be passed to the  ##
##    macro. Therefore ...,src/sprites,... will represent "src/sprites"   ##
##    folder, whereas ...,  src/sprites,... means "  src/sprites" folder. ##
##  * You can omit parameters by leaving them empty.                      ##
##  * Parameters (4) and (5) are optional and generally not required.     ##
############################################################################
