##-----------------------------LICENSE NOTICE------------------------------------
##  This file is part of CPCtelera: An Amstrad CPC Game Engine 
##  Copyright (C) 2020 ronaldo / Fremos / Cheesetea / ByteRealms (@FranGallegoBR)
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

###########################################################################
##                        CPCTELERA ENGINE                               ##
##                     Build configuration file                          ##
##-----------------------------------------------------------------------##
## This file is intendend for you to be able to config the way in which  ##
## you would like to build this example of use of the CPCtelera Engine.  ##
## Below you will find several configuration sections with the macros    ##
## available to configure the build, along with explanation comments to  ##
## help you understand what they do. Please, change everything you want. ##
###########################################################################

## CPCTELERA MAIN PATH
##   Sets CPCTelera main path for accessing tools and configuration. This 
##   variable must point to the folder where source and tools are contained.
##   Setup creates and environment variable that will be generally used.
##   However, when environment variable is not available, this variable 
##   should have the correct value for the project to compile.
##   If you change folder structure, CPCT_PATH should reflect this change.
##   This variable should always have the absolute path value.
##
#>> Uses environment variable $(CPCT_PATH)

####
## SECTION 1: Project configuration 
##
## This section establishes source and object subfolders and the binary objects to
## be built. Normally, you want to change the OBJ files you want to be built, selecting
## only the ones that contain the actual code that will be used by you in your application.
#####

# Name of the project (without spaces, as it will be used as filename)
#   and Z80 memory location where code will start in the generated binary
#
# Z80CODELOC = base of the DEFAULT _CODE/_DATA areas (everything except the
# few modules explicitly tagged _CODE_BOOT). 0x0300 fills the gap that used
# to be dead zero-padding between the fixed low structures (transparency
# table, banking stub, ending ~0x213) and the old 0x4000 start — see
# CLAUDE.md's memory-map notes.
#
# _CODE_BOOT (main.s, sys/system.s, sys/mem.s — whatever must run before
# cpct_setVideoMode_asm disables the lower ROM) is NOT pinned. sdld places
# it right after _DATA (currently ~0x81B6). Any address >= 0x4000 that is
# always-RAM works for the "runs before ROM disable" requirement — it does
# NOT have to be exactly 0x4000. A dead `BOOTCODELOC := 0x4000` used to sit
# here claiming otherwise; it was never wired into Z80CCLINKARGS (no
# -Wl-b_CODE_BOOT flag) so it did nothing. If the banking-overlay work
# (see docs/superpowers/plans/decktower-*.md, "Fase 4") ever needs the
# 0x4000-0x7FFF window fully free, _CODE_BOOT gets an explicit -Wl-b pin
# to a high address THEN, deliberately, not by a stale default here.
PROJNAME    := DeckTower
Z80CODELOC  := 0x0300

##
## Folders 
##
## SRCDIR      = Source files for the project
## DSKFILESDIR = Input files to be added to the final DSK production
## OBJDIR      = Object files generated on compilation
##
SRCDIR      := src
DSKFILESDIR := dsk
OBJDIR      := obj

##
## File extensions
##
## C_EXT      = C source files that will be automatically compiled
## ASM_EXT    = ASM source files that will be automatically compiled
## BIN_EXT    = Binary files that will be automatically converted to C source files for compilation
## OBJ_EXT    = Object files generated after compilation
## DSKINC_EXT = Flag object files generated after file inclusion into DSK (to signal that a file has been included)
##
C_EXT      := c
ASM_EXT    := s
BIN_EXT    := bin
OBJ_EXT    := rel
DSKINC_EXT := dskinc

##
## Output Binaries Configuration
##
## IHXFILE = Binary file that SDCC produces after compilation and linkage
## BINFILE = Binary file that is finally included in DSK and CDT (produced by Hex2Bin)
## CDT     = CDT file produced
## DSK     = DSK file produced
## DSKINC  = Flag object file produced to signal DSK already has all include files in it
##
IHXFILE := $(OBJDIR)/$(PROJNAME).ihx
BINFILE := $(OBJDIR)/$(PROJNAME).bin
CDT     := $(PROJNAME).cdt
DSK     := $(PROJNAME).dsk
SNA     := $(PROJNAME).sna
DSKINC  := $(OBJDIR)/$(DSK).$(DSKINC_EXT)

##
## TARGETs generated by Makefile: remove those you don't want to be generated
##
##  $(CDT):    Generates the CDT file with main binary
##  $(DSK):    Generates the DSK file with main binary
##  $(SNA):    Generates the SNA file with main binary
##  $(DSKINC): Includes all files from DSKFILESDIR into DSK as binaries 
##
## $(CDT) dropped from TARGET: the engine's cpc2cdt tool has a header-detection
## heuristic (checks whether the first 128 bytes of the binary happen to look
## like an AMSDOS/PLUS3DOS header by checksum coincidence) that misfires on
## some DeckTower binaries, aborting with "short read while reading PLUS3DOS
## header" — a bug in cfg/modules/cdtman.mk's INSERT_NEXT_FILE_INTO_CDT (missing
## -m cpcraw to force raw mode), not in DeckTower's code. DSK/SNA are unaffected
## and are what the emulator scripts (cpct_winape/cpct_rvm) actually load.
## Re-add $(CDT) here once that's fixed upstream, or if a real .cdt is needed.
##
## $(SNA) dropped from TARGET (loader-banking branch, V.217): a .sna snapshot
## restores RAM + machine state with no disc in the drive and resumes
## execution wherever it was captured — it never re-runs AMSDOS RUN" from
## scratch. Since _main's first action is now sys_loader_seed_banks (a disc
## read for CARDS.BIN etc.), a snapshot taken before or during the seed
## sequence cannot resume correctly: its first CAS IN OPEN fails with no disc
## context, hitting sl_disc_error's red-border HALT — the same failure path,
## and visually identical to, the 64K-machine halt. The DSK/SNA-loading
## emulator scripts that actually matter for this project use --disk-a= (or
## cpct_winape -as / cpct_rvm -as), not a raw .sna load, so this costs nothing.
## Re-add $(SNA) here only if a snapshot workflow that boots past the loader
## from disc first (e.g. --disk-a= plus a mid-run snapshot) is set up.
TARGET := $(DSK) $(DSKINC)

##
## OBJS2CLEAN: Additional objects to be removed when running "make clean"
##
OBJS2CLEAN :=

####
## SECTION 2: TOOL PATH CONFIGURATION
##
## Paths are configured in the global_paths.mk configuration file included 
## here. You may overwrite the values of path variables after the include 
## if you wanted specific configuration for this project.
####
include $(CPCT_PATH)/cfg/global_paths.mk

####
## SECTION 3: COMPILATION CONFIGURATION
##
##   Flags used to configure the compilation of your code. They are usually 
##   fine for most of the projects, but you may change them for special uses.
#####
Z80CCFLAGS    := -Wa -I$(CPCT_SRC),-I$(SRCDIR)
Z80ASMFLAGS   := -l -o -s
Z80CCINCLUDE  := -I$(CPCT_SRC) -I$(SRCDIR) 
## Z80CCLINKARGS := -mz80 --no-std-crt0 -Wl-u \
##                  --code-loc $(Z80CODELOC) \
##                  --data-loc 0 \
##                  -Wl-b_MSG_BUF0=0x8800 \
##                  -l$(CPCT_LIB)

Z80CCLINKARGS := -mz80 --no-std-crt0 -Wl-u \
                  --code-loc $(Z80CODELOC) \
                  --data-loc 0 \
                  -Wl-b_SCRATCH=0xAC00 \
                  -Wl-b_ENEMY_BUF=0xB120 \
                  -Wl-b_CARD_BUF=0xB4E0 \
                  -Wl-b_PLAYER_BUF=0xB630 \
                  -Wl-b_NODES_BUF=0xB770 \
                  -Wl-b_ICONS_BUF=0xB7B8 \
                  -Wl-b_COMBAT_TILESET_BUF=0xB7E0 \
                  -Wl-b_INV_STAGE=0xB9C0 \
                  -l$(CPCT_LIB)

# *** _DATA LINKS INSIDE THE 0x4000-0x7FFF BANKING WINDOW. *** Since this
# branch shrank _CODE (sprite-to-bank migration), plain _DATA lands well
# inside 0x4000-0x7FFF and STRADDLES 0x8000 as more code/data has landed
# since (verified against obj/DeckTower.map at any given build — don't
# trust a specific address here, it moves; the point is it starts inside
# the window). That is safe ONLY because every bank-copy call pages a bank in, copies,
# and pages back out within one DI-protected stub call — nothing reads or
# writes _DATA while a bank is left paged in. Every bank staging buffer below
# is therefore its OWN -Wl-b-pinned area, never plain _DATA and never
# _CODE_BOOT: a plain `.ds` in _DATA for a future bank family (e.g. bank 2
# market/rest/chest art) would silently read/write into whatever bank is
# paged in instead of normal RAM — no build error, no link warning, just a
# sprite drawn from garbage. Keep pinning new buffers the same way.
#
# The chain of plain REL scratch areas, pinned by the -Wl-b flags above, live
# in the RAM just above the AMSDOS reserved block (0xA700-0xABFF: drive/user
# vars, OPENIN/OPENOUT FCBs, the 512-byte sector buffer at 0xA9B0,
# directory checksums — CPCWiki "AMSDOS Memory Map"), contiguous end to end:
#
#   _SCRATCH    0xAC00, 1312 bytes -> 0xB120  (src/sys/compression.s's
#               _scratch_buf).  Shared by sys/messages.s's banner background
#               capture (uses the first 1024) AND market/rest/reward sprite-
#               pack unpacking (uses up to 1312).  Safe to share: those
#               screens and combat's message banners are never live at the
#               same time.
#   _ENEMY_BUF  0xB120, 960 bytes  -> 0xB4E0  (src/game/combat.s's
#               gc_enemy_gfx — the 2-3 on-screen enemies' decompressed
#               sprite frames).  Disjoint from _SCRATCH, so a combat turn
#               banner (which writes into _SCRATCH's first 1024) does not
#               disturb the enemy frames.
#   _CARD_BUF   0xB4E0, 336 bytes  -> 0xB630  (gc_draw_card's per-frame
#               unpack staging, bank 0 CARDS payload).
#   _PLAYER_BUF 0xB630, 320 bytes  -> 0xB770  (combat.s player sprite
#               unpack staging, bank 0 PLAYER payload).
#   _NODES_BUF  0xB770, 72 bytes   -> 0xB7B8  (map.s node icon unpack
#               staging, bank 1 NODES payload).
#   _ICONS_BUF  0xB7B8, 40 bytes   -> 0xB7E0  (combat.s small-icon unpack
#               staging, bank 0 ICONS payload).
#   _COMBAT_TILESET_BUF 0xB7E0, 480 bytes -> 0xB9C0  (game/combat.s combat
#               background tileset — bank 0 COMBAT payload, seeded whole
#               since easytilemaps needs the full 15-tile flat array
#               resident, not per-frame staging like the others).
#   _INV_STAGE  0xB9C0, 39 bytes -> 0xB9E7  (game/inventory.s's inv_row_
#               stage — one-row landing buffer for streaming the potion
#               inventory overlay's background capture to/from extra RAM
#               bank 3, see game/inventory.h.s). Same reason as every
#               other buffer here: plain _DATA lands inside 0x4000-0x7FFF,
#               and this one is passed directly as HL/DE to sys_mem_copy_
#               to/from_bank, which corrupts silently (reads/writes the
#               paged bank instead of normal RAM) if not pinned outside
#               the window. Chain ends at 0xB9E7.
#
#   *** HARD-CODED ADJACENT ADDRESSES, THE WHOLE CHAIN. ***  Each buffer
#   starts exactly where the previous one ends — _ENEMY_BUF at
#   0xAC00 + 1312 = 0xB120, and so on through _INV_STAGE. If any
#   buffer ever grows, every -Wl-b address after it in the chain must be
#   bumped to match, or two buffers silently overlap. If a new buffer is
#   ever inserted, keep the chain contiguous — insert it in place and
#   re-pin everything after it, don't just tack it onto the end with a gap.
#   Stack (SP left by firmware ~0xBFF8) then has 0xB9E7..0xBFF8 ~= 1.6KB
#   clear — unmeasured margin, watch it if more buffers get chained here.
#
# 0xAC00 was tried once before (commit 132c979) and failed at runtime
# (card sprites stopped drawing); that attempt predated knowing the
# AMSDOS block ends exactly at 0xABFF.  Retried on that basis and
# emulator-verified from V.201 onward (market/rest/reward icons, card
# sprites, enemy sprites, message banners all OK).
#
# Why not use ABS + .org directly?  ASxxxx's sdas/sdld silently ignore
# .org inside ABS areas unless the linker is given an explicit -b flag.
# Without the flag the area would land at 0x0000, clobbering the
# transparency table and crashing the game on the first banner.
#
# Why the runtime init?  Because the buffer sits above the continuous
# AMSDOS load image, hex2bin does not emit initialised contents for it.
# sys_messages_init() zeroes the 1024 bytes at startup so the first
# cpct_getScreenToSprite_asm capture reads clean memory.
####
## SECTION 4: CALCULATED FOLDERS, SUBFOLDERS AND FILES
##
##  These macros calculate code subfolders, get all the source files and generate
##  the corresponding subfolders and files in the object directory. All subfolders
##  and files with source extension found are added, up to 1 level of depth in
##  folder structure inside the main source directory.
####
include $(CPCT_PATH)/cfg/global_functions.mk

# Convert images, tilemaps and music
include cfg/image_conversion.mk
include cfg/tilemap_conversion.mk
include cfg/music_conversion.mk
# Create compressed packs and manage CDT
include cfg/compression.mk
include cfg/cdt_manager.mk
# Exporters to other platforms
include cfg/export/android.mk

# Calculate all subdirectories
SUBDIRS       := $(filter-out ., $(shell find $(SRCDIR) -type d -print))
OBJDSKINCSDIR := $(OBJDIR)/$(DSKFILESDIR)
OBJSUBDIRS    := $(OBJDSKINCSDIR) $(foreach DIR, $(SUBDIRS), $(patsubst $(SRCDIR)%, $(OBJDIR)%, $(DIR)))

# Calculate all source files
CFILES         := $(foreach DIR, $(SUBDIRS), $(wildcard $(DIR)/*.$(C_EXT)))
CFILES         := $(filter-out $(IMGCFILES), $(CFILES))
ASMFILES       := $(foreach DIR, $(SUBDIRS), $(wildcard $(DIR)/*.$(ASM_EXT)))
ASMFILES       := $(filter-out $(IMGASMFILES), $(ASMFILES))
BIN2CFILES     := $(foreach DIR, $(SUBDIRS), $(wildcard $(DIR)/*.$(BIN_EXT)))
BIN2CFILES     := $(filter-out $(IMGBINFILES), $(BIN2CFILES))
DSKINCSRCFILES := $(wildcard $(DSKFILESDIR)/*)

# Calculate all object files
BIN_OBJFILES   := $(patsubst %.$(BIN_EXT), %.$(C_EXT), $(BIN2CFILES))
CFILES         := $(filter-out $(BIN_OBJFILES), $(CFILES))
GENC_OBJFILES  := $(patsubst $(SRCDIR)%, $(OBJDIR)%, $(patsubst %.$(C_EXT), %.$(OBJ_EXT), $(IMGCFILES)))
GENASM_OBJFILES:= $(patsubst $(SRCDIR)%, $(OBJDIR)%, $(patsubst %.$(ASM_EXT), %.$(OBJ_EXT), $(IMGASMFILES)))
C_OBJFILES     := $(patsubst $(SRCDIR)%, $(OBJDIR)%, $(patsubst %.$(C_EXT), %.$(OBJ_EXT), $(BIN_OBJFILES) $(CFILES)))
ASM_OBJFILES   := $(patsubst $(SRCDIR)%, $(OBJDIR)%, $(patsubst %.$(ASM_EXT), %.$(OBJ_EXT), $(ASMFILES)))
DSKINCOBJFILES := $(foreach FILE, $(DSKINCSRCFILES), $(patsubst $(DSKFILESDIR)/%, $(OBJDSKINCSDIR)/%, $(FILE)).$(DSKINC_EXT))
OBJFILES       := $(C_OBJFILES) $(ASM_OBJFILES)
GENOBJFILES    := $(GENC_OBJFILES) $(GENASM_OBJFILES)
NONLINKGENFILES:= $(IMGBINFILES)

# Force the CARDS.BIN payload (dsk/CARDS.BIN symlink -> generated
# src/assets/sprites/cards.bin) to be re-added to the DSK whenever the
# generated file changes (the img2sp bin CONVERT of assets/cards.png).
obj/dsk/CARDS.BIN.$(DSKINC_EXT): src/assets/sprites/cards.bin

# Force the PLAYER.BIN payload (dsk/PLAYER.BIN symlink -> generated
# src/assets/sprites/player.bin) to be re-added to the DSK whenever the
# generated file changes (the img2sp bin CONVERT of assets/player.png).
obj/dsk/PLAYER.BIN.$(DSKINC_EXT): src/assets/sprites/player.bin

# Force the NODES.BIN payload (dsk/NODES.BIN symlink -> generated
# src/assets/sprites/nodes.bin) to be re-added to the DSK whenever the
# generated file changes (the img2sp bin CONVERT of assets/nodes.png).
obj/dsk/NODES.BIN.$(DSKINC_EXT): src/assets/sprites/nodes.bin

# Force the ENEMIES.BIN payload (dsk/ENEMIES.BIN symlink -> generated
# src/assets/sprites/enemies.bin) to be re-added to the DSK whenever the
# generated file changes (the img2sp bin CONVERT of assets/enemies.png).
obj/dsk/ENEMIES.BIN.$(DSKINC_EXT): src/assets/sprites/enemies.bin

# Force the ICONS.BIN payload (dsk/ICONS.BIN symlink -> generated
# src/assets/sprites/small_icons.bin) to be re-added to the DSK whenever the
# generated file changes (the img2sp bin CONVERT of assets/small_icons.png).
obj/dsk/ICONS.BIN.$(DSKINC_EXT): src/assets/sprites/small_icons.bin

# Force the COMBAT.BIN payload (dsk/COMBAT.BIN symlink -> generated
# src/assets/maps/combat-tileset.bin) to be re-added to the DSK whenever the
# generated file changes (the img2sp zgtiles/bin CONVERT of
# assets/maps/combat-tileset.png).
obj/dsk/COMBAT.BIN.$(DSKINC_EXT): src/assets/maps/combat-tileset.bin
