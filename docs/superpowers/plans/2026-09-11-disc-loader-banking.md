# Disc Loader + 128K Asset Banking — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move DeckTower's `cards` sprite blob (then the other sprite blobs) out of the resident binary into an Amstrad 128K extra RAM bank, seeded from disc at boot, freeing ~9.4 KB (then ~14 KB total) of conventional RAM with no change to game behaviour.

**Architecture:** The game stays a single AMSDOS-autorun binary. `_main`, before disabling firmware, calls a new `src/sys/loader.s`: black out the palette, reconnect AMSDOS with `KL INIT BACK`, probe for 128K, then for each row of a payload table `{filename, bank, offset}` read the file off the DSK via firmware `CAS IN OPEN`/`DIRECT`/`CLOSE` into screen RAM as staging and copy it into its bank with the existing `sys_mem_copy_to_bank`. In game, `gc_draw_card` (already in `src/game/ui.s`) copies the one 336-byte card frame it needs from the bank into a small resident buffer before its existing blit.

**Tech Stack:** Z80 assembly (sdasz80/sdcc via CPCtelera), CPCtelera `img2sp` asset pipeline, `iDSK` for disc images, the `1984` emulator via the `cpc-screenshot` skill for verification (no unit-test framework — every task's gate is a build + `.map` check + emulator screenshot).

**Spec:** `docs/superpowers/specs/2026-09-11-disc-loader-banking-design.md` (read it first — it carries the rationale and the firmware register conventions this plan uses verbatim).

## Global Constraints

- Target is **128K only**. No monolithic/64K fallback build. On a 64K machine the loader sets the border red and `HALT`s.
- No `.cdt` target (`cpc2cdt` is broken for DeckTower binaries — see `CLAUDE.md`). DSK/SNA only.
- **No hardcoded addresses copied by hand.** In-bank asset offsets come from generated constants; load/run addresses come from the build.
- Firmware entry points (verified in the spike, verbatim from SOFT968):
  - `KL INIT BACK` = `#BCCE` — entry `C`=ROM select (7 = AMSDOS on 6128), `DE`=lowest usable RAM byte, `HL`=highest. Exit `DE`/`HL`=new pool bounds, `AF`+`B` corrupt.
  - `CAS IN OPEN` = `#BC77` — entry `B`=filename length, `HL`=filename addr, `DE`=2 KB buffer addr. Exit carry set = OK; `HL`=header buffer, `DE`=data addr, `BC`=logical length, `A`=type. Carry clear = failed.
  - `CAS IN DIRECT` = `#BC83` — entry `HL`=address to load the whole file at.
  - `CAS IN CLOSE` = `#BC7A` — no entry conditions; stops the drive motor.
- Staging during the seed (nothing drawn yet): file body → `0xC000`–`0xF7FF` (14 KB), `CAS IN OPEN` header buffer → `0xF800`–`0xFFFF` (2 KB). **Payload ceiling 14 KB per file.**
- Banking primitives already exist in `src/sys/mem.s` and are unchanged: `sys_mem_init` (installs the `0x0200` stub), `sys_mem_copy_to_bank` (`A`=bank 0-3, `HL`=source in normal RAM outside `0x4000`-`0x7FFF`, `DE`=dest offset inside the bank i.e. `0x4000`+offset, `BC`=count; carry set on failure), `sys_mem_copy_from_bank` (same, other direction).
- `_SCRATCH` is pinned at `0xAC00` (1312 B) and `_ENEMY_BUF` at `0xB120` (960 B) via `-Wl-b` in `cfg/build_config.mk`; their adjacency is hard-coded. A new pinned buffer goes **after** `_ENEMY_BUF` (`0xB120 + 960 = 0xB4E0`), and the firmware stack near `0xBFF8` is the ceiling.
- After every task that changes the binary: bump `_game_version_string` in `src/game/app.s` and run `./code-server-compile.sh` (per `CLAUDE.md`). Current version: `V.211`.

---

## File Structure

| File | State | Responsibility |
|---|---|---|
| `src/sys/loader.s` | create | `sys_loader_seed_banks`: palette blackout, `KL INIT BACK` reconnect, 128K probe, the seed loop, the payload table |
| `src/sys/loader.h.s` | create | `LOADER_*` constants (staging addresses, AMSDOS ROM number) — comment-only per project convention, real symbols go in `globals.inc` |
| `src/main.s` | modify | call `sys_loader_seed_banks` as the first line of `_main` |
| `src/globals.inc` | modify | `.globl sys_loader_seed_banks`, `.globl _card_buf`, plus the bank/offset constants' symbols if any need cross-module visibility |
| `src/game/ui.s` | modify | `gc_draw_card`: `sys_mem_copy_from_bank` the frame into `_card_buf` before the existing blit; add `_card_buf` to its `_DATA`/pinned area |
| `src/game/ui.h.s` | create (or fold into globals) | `CARDS_BANK` = 0, `S_CARDS_FRAME_BYTES` = 336 |
| `cfg/image_conversion.mk` | modify | `cards.png`: `SET_OUTPUT c` → `SET_OUTPUT bin` |
| `cfg/build_config.mk` | modify | add `-Wl-b_CARD_BUF=0xB4E0` to `Z80CCLINKARGS`; add the CARDS.BIN-to-DSK hook |
| `dsk/CARDS.BIN` | create (symlink) | committed symlink → `../src/assets/sprites/cards.bin`, so the `DSKFILESDIR` wildcard adds the regenerated payload to the DSK each build |
| `docs/superpowers/plans/...` | — | this file (progress checkboxes) |

---

## Task 1: Loader module skeleton — blackout + AMSDOS reconnect, no seed yet

**Files:**
- Create: `src/sys/loader.s`
- Create: `src/sys/loader.h.s`
- Modify: `src/main.s` (the `_main::` label, currently at `src/main.s:81`)
- Modify: `src/globals.inc` (after `.globl sys_mem_init`)
- Test: emulator screenshot + `obj/DeckTower.map`

**Interfaces:**
- Consumes: `sys_mem_init` (from `src/sys/mem.s`, already `.globl`'d).
- Produces: `sys_loader_seed_banks` — no args, no return value, modifies `AF BC DE HL`. Called once at the top of `_main` with firmware alive.

- [ ] **Step 1: Write `src/sys/loader.h.s`**

```
;;-----------------------------------------------------------------------------
;;  loader.h.s -- disc-loader constants (see docs/superpowers/specs/
;;  2026-09-11-disc-loader-banking-design.md). Comment + EQU only, per the
;;  project's .h.s convention; the callable symbol is in globals.inc.
;;-----------------------------------------------------------------------------
LOADER_AMSDOS_ROM   = 7        ;; ROM select number of AMSDOS on the 6128
LOADER_POOL_LOW     = 0x0040   ;; lowest usable RAM byte passed to KL INIT BACK
LOADER_POOL_HIGH    = 0xABFF   ;; highest -- AMSDOS re-reserves ~0x500 down to 0xA700
LOADER_STAGE_ADDR   = 0xC000   ;; CAS IN DIRECT target (screen RAM, 14 KB free here at boot)
LOADER_HDRBUF_ADDR  = 0xF800   ;; CAS IN OPEN 2 KB header record buffer (last 2 KB of screen)
LOADER_STAGE_MAX    = 0x3800   ;; 14 KB -- payload ceiling per file

;; Gate Array port for palette / border writes
LOADER_GA_PORT      = 0x7F00
```

- [ ] **Step 2: Write `src/sys/loader.s` (skeleton — blackout + reconnect + return)**

```
;;=============================================================================
;;  loader.s -- seeds the 128K extra RAM banks from disc at boot.
;;
;;  Called first thing in _main, BEFORE sys_system_disable_firmware, so the
;;  firmware Cassette Manager is still available. See the design doc for the
;;  full flow and the firmware register conventions.
;;=============================================================================
.module loader

.include "cpctelera.h.s"
.include "sys/loader.h.s"
.include "globals.inc"

.area _CODE_BOOT

;;-----------------------------------------------------------------------------
;; sys_loader_seed_banks
;;   Blackout the palette, reconnect AMSDOS, (probe 128K + seed banks -- added
;;   in later tasks), return. Runs with firmware alive.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sys_loader_seed_banks::
    call sl_blackout_palette
    call sl_reconnect_amsdos
    ret

;;-----------------------------------------------------------------------------
;; sl_blackout_palette (internal)
;;   Set all 16 pens AND the border to hardware black (Gate Array colour 0x14)
;;   so the VRAM churn while a file stages through 0xC000 is invisible.
;;   game_app_init reloads _g_palette0 afterwards.
;;   Modified: AF, BC
;;-----------------------------------------------------------------------------
sl_blackout_palette:
    ld bc, #LOADER_GA_PORT
    xor a                          ;; a = pen 0
slbp_loop:
    out (c), a                     ;; select pen a
    push af
    ld a, #0x54                    ;; GA hardware black (0x40 | 0x14)
    out (c), a
    pop af
    inc a
    cp #0x10
    jr c, slbp_loop
    ld a, #0x10                    ;; select border
    out (c), a
    ld a, #0x54
    out (c), a
    ret

;;-----------------------------------------------------------------------------
;; sl_reconnect_amsdos (internal)
;;   BASIC's RUN" launched us via MC START PROGRAM, which shut down every RSX
;;   and background ROM -- CAS IN * currently points at the cassette ROM.
;;   KL INIT BACK re-inits AMSDOS (ROM 7); it re-reserves 0xA700-0xABFF.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sl_reconnect_amsdos:
    ei
    ld c, #LOADER_AMSDOS_ROM
    ld de, #LOADER_POOL_LOW
    ld hl, #LOADER_POOL_HIGH
    call 0xBCCE                     ;; KL INIT BACK
    ret
```

- [ ] **Step 3: Add the globl**

In `src/globals.inc`, immediately after the line `.globl sys_mem_init`:

```
.globl sys_loader_seed_banks
```

- [ ] **Step 4: Hook into `_main`**

In `src/main.s`, change:

```
_main::
   call sys_system_disable_firmware
```

to:

```
_main::
   call sys_loader_seed_banks       ;; seed the 128K banks from disc (firmware alive)
   call sys_system_disable_firmware
```

- [ ] **Step 5: Build**

```bash
cd /config/workspace/DeckTower && make recode 2>&1 | tail -20
```

Expected: links cleanly, prints `Highest address` (a few bytes higher than `0x82ED`), creates `DeckTower.dsk`/`.sna`.

- [ ] **Step 6: Emulator check**

```bash
cd /config/workspace/DeckTower
nohup /config/workspace/tools/1984/run.sh --headless --6128 --memory=128 \
  --disk-a=DeckTower.dsk --autostart=decktowe --pilot --pilot-replies-stderr \
  > /tmp/t1.log 2> /tmp/t1.err & disown
sleep 6
cd /config/workspace/.claude/skills/cpc-screenshot
PTY=$(sed -n 's/.*PTY: \(\/dev\/pts\/[0-9]*\).*/\1/p' /tmp/t1.err)
python3 scripts/pilot_ctl.py "$PTY" "wait quiet 40 3000" 30 -- "key-tap Space 6" 1 -- "wait quiet 40 2500" 30 -- "crop /tmp/t1.ppm 64 41 640 200 1" 3
python3 scripts/ppm2png.py /tmp/t1.ppm /tmp/t1.png --downsample-4to1
pkill -9 -f "1984-v0" || true
```

Expected: after a brief black flash at boot, the game reaches its normal first screen (map / combat) exactly as `V.211` — `KL INIT BACK` and the blackout must not break the existing boot. Read `/tmp/t1.png` to confirm.

- [ ] **Step 7: Commit**

```bash
cd /config/workspace/DeckTower
git add src/sys/loader.s src/sys/loader.h.s src/main.s src/globals.inc
git commit -m "feat(loader): module skeleton — palette blackout + AMSDOS reconnect"
```

---

## Task 2: 128K probe

**Files:**
- Modify: `src/sys/loader.s` (add `sl_probe_128k`, call it from `sys_loader_seed_banks`)
- Test: emulator screenshot (128K = boots; document the 64K path)

**Interfaces:**
- Consumes: `sys_mem_init`, `sys_mem_copy_to_bank`, `sys_mem_is_128k` (all `.globl`'d in `src/sys/mem.s`/`globals.inc`).
- Produces: `sys_loader_seed_banks` now HALTs with a red border on a 64K machine; on 128K it sets `sys_mem_is_128k` = 1 and continues.

- [ ] **Step 1: Add the probe to `src/sys/loader.s`**

Insert before `sl_blackout_palette`:

```
;;-----------------------------------------------------------------------------
;; sl_probe_128k (internal)
;;   sys_mem_detect is a no-op (its test byte lands outside the window -- see
;;   sys/mem.s). Probe here instead, in-window, save/restore: stash the byte
;;   at 0x4000 (start of _CODE), write 0xAA there, use the stub to copy a
;;   0x55 byte INTO bank 0 at 0x4000, read 0x4000 back from normal RAM.
;;     0xAA still there -> the bank write went somewhere independent -> 128K
;;     0x55            -> bank aliases normal RAM -> 64K
;;   Restores the saved byte either way. On 64K: red border + HALT.
;;   Sets sys_mem_is_128k on success.
;;   Modified: AF, BC, DE, HL
;;-----------------------------------------------------------------------------
sl_probe_128k:
    call sys_mem_init                 ;; install the 0x0200 stub (plain LDIR)

    ld a, (0x4000)
    ld (sl_saved_4000), a             ;; save

    ld a, #0xAA
    ld (0x4000), a                    ;; marker in normal RAM

    ld a, #0x55
    ld (sl_probe_src), a
    ld a, #1
    ld (sys_mem_is_128k), a           ;; force so copy_to_bank will act
    xor a                             ;; bank 0
    ld hl, #sl_probe_src              ;; source (normal RAM, outside window)
    ld de, #0x4000                    ;; dest offset -> window address 0x4000
    ld bc, #1
    call sys_mem_copy_to_bank         ;; writes 0x55 into bank 0 at 0x4000

    ld a, (0x4000)                    ;; read back from normal RAM
    ld b, a
    ld a, (sl_saved_4000)
    ld (0x4000), a                    ;; restore BEFORE branching
    ld a, b
    cp #0xAA
    jr z, slp_128k                    ;; marker survived -> independent bank

    ;; 64K -> red border, halt forever
    ld bc, #LOADER_GA_PORT
    ld a, #0x10
    out (c), a
    ld a, #0x4C                       ;; GA bright red (0x40 | 0x0C)
    out (c), a
    di
slp_hang:
    halt
    jr slp_hang

slp_128k:
    ld a, #1
    ld (sys_mem_is_128k), a
    ret

sl_saved_4000: .db 0
sl_probe_src:  .db 0
```

- [ ] **Step 2: Call it**

In `sys_loader_seed_banks`, between the blackout and the reconnect:

```
sys_loader_seed_banks::
    call sl_blackout_palette
    call sl_probe_128k
    call sl_reconnect_amsdos
    ret
```

- [ ] **Step 3: Build**

```bash
cd /config/workspace/DeckTower && make recode 2>&1 | tail -5
```

Expected: clean link.

- [ ] **Step 4: Emulator check (128K — must still boot)**

Same commands as Task 1 Step 6 (`--memory=128`). Expected: brief black, then the game's normal first screen. The probe must be transparent on 128K.

- [ ] **Step 5: Emulator check (64K — must halt with red border)**

```bash
cd /config/workspace/DeckTower
nohup /config/workspace/tools/1984/run.sh --headless --6128 --memory=64 \
  --disk-a=DeckTower.dsk --autostart=decktowe --pilot --pilot-replies-stderr \
  > /tmp/t2b.log 2> /tmp/t2b.err & disown
sleep 6
cd /config/workspace/.claude/skills/cpc-screenshot
PTY=$(sed -n 's/.*PTY: \(\/dev\/pts\/[0-9]*\).*/\1/p' /tmp/t2b.err)
python3 scripts/pilot_ctl.py "$PTY" "wait quiet 40 3000" 30 -- "crop /tmp/t2b.ppm 0 0 768 272 1" 3
python3 scripts/ppm2png.py /tmp/t2b.ppm /tmp/t2b.png
pkill -9 -f "1984-v0" || true
```

Expected: `/tmp/t2b.png` shows a bright-red border framing a black centre, frozen (the game never starts). If instead the game boots or shows garbage, the probe's save/restore is wrong — the byte at `0x4000` must be identical before and after.

- [ ] **Step 6: Commit**

```bash
cd /config/workspace/DeckTower
git add src/sys/loader.s
git commit -m "feat(loader): 128K probe — red-border halt on a 64K machine"
```

---

## Task 3: Asset pipeline — `cards.png` to a raw `.bin` on the DSK

**Files:**
- Modify: `cfg/image_conversion.mk:74` (the `cards.png` CONVERT line, and the `SET_OUTPUT` around it)
- Create: `dsk/CARDS.BIN` (symlink)
- Modify: `cfg/build_config.mk` (hook `src/assets/sprites/cards.bin` regeneration into the DSK build)
- Modify: `src/game/ui.s` and any header that referenced `_s_cards_00` / `S_CARDS_*` so the build still links
- Test: `iDSK` catalog listing + `obj/DeckTower.map`

**Interfaces:**
- Consumes: nothing new.
- Produces: `DeckTower.dsk` gains a second catalog entry `CARDS.BIN` (9744 bytes, 29 frames × 336); `_s_cards_00` is gone from `_CODE`; `S_CARDS_WIDTH`/`S_CARDS_HEIGHT` still resolve (kept in `src/game/combat.h.s:82-83`).

- [ ] **Step 1: Switch `cards.png` to binary output**

In `cfg/image_conversion.mk`, the `c`-output CONVERT block ends before the `SET_OUTPUT bin` line (currently line ~92). Move the `cards.png` line below `SET_OUTPUT bin`. Concretely, delete this line from the `c` block:

```
$(eval $(call IMG2SP, CONVERT         , assets/cards.png , 16, 42, s_cards, ,))
```

and add it right after the existing `$(eval $(call IMG2SP, SET_OUTPUT , bin ))`:

```
$(eval $(call IMG2SP, CONVERT         , assets/cards.png , 16, 42, s_cards, ,))
```

- [ ] **Step 2: Regenerate assets, confirm `cards.bin` appears**

```bash
cd /config/workspace/DeckTower && make cleanall && make 2>&1 | tail -30
ls -la src/assets/sprites/cards.bin
```

Expected: `make` FAILS at the link step (`_s_cards_00` undefined — `gc_draw_card` in `src/game/ui.s` still references it). `src/assets/sprites/cards.bin` exists and is 9744 bytes. This failure is expected and fixed in Task 4; this task only lands the pipeline + DSK plumbing, so proceed and let Task 4 close the loop. (If you want a green build at every task boundary, do Tasks 3 and 4 as one commit — they are coupled.)

Actually — **do Task 3 and Task 4 in a single commit.** Continue to Task 4 now without committing.

- [ ] **Step 3: Create the DSK symlink**

```bash
cd /config/workspace/DeckTower
mkdir -p dsk
ln -sf ../src/assets/sprites/cards.bin dsk/CARDS.BIN
```

- [ ] **Step 4: Verify `DSKFILESDIR` picks it up**

`cfg/build_config.mk` already has `DSKFILESDIR := dsk`. The `global_main_makefile.mk` `ADDFILETODSK` foreach runs `file` on each `dsk/*` entry; `cards.bin` is binary so it uses `ADDBINFILETODSK` = `iDSK <dsk> -i dsk/CARDS.BIN -t 1 -f`. `iDSK` stores it under the 8.3 name `CARDS.BIN`.

No `cfg/build_config.mk` change is needed for the *add* — but the symlink's target is regenerated during PREBUILD, and the `.dskinc` flag file in `obj/dsk/` must be invalidated when it changes. Add to `cfg/build_config.mk`, at the very end of the file:

```makefile
# Force the CARDS.BIN payload (symlink -> generated src/assets/sprites/cards.bin)
# to be re-added to the DSK whenever the generated file changes.
obj/dsk/CARDS.BIN.$(DSKINC_EXT): src/assets/sprites/cards.bin
```

- [ ] **Step 5: (deferred — build + verify happens at the end of Task 4)**

---

## Task 4: `gc_draw_card` reads the frame from bank 0

**Files:**
- Modify: `src/game/ui.s` (`gc_draw_card`, currently at the bottom of the file; add `_card_buf` to its area)
- Create: `src/game/ui.h.s` (constants)
- Modify: `src/game/ui.s` includes (add `game/ui.h.s`)
- Modify: `src/globals.inc` (`.globl _card_buf`)
- Modify: `cfg/build_config.mk` (`-Wl-b_CARD_BUF=0xB4E0` in `Z80CCLINKARGS`)
- Test: emulator — every card frame renders in all five `gc_draw_card` consumers

**Interfaces:**
- Consumes: `sys_mem_copy_from_bank` (`A`=bank, `HL`=in-bank source addr = `0x4000`+offset, `DE`=dest in normal RAM, `BC`=count; carry set on failure — but by this point the loader guaranteed 128K).
- Produces: `_card_buf` (336-byte resident buffer at `0xB4E0`); `gc_draw_card` unchanged signature (`A`=card id + upgrade bit, `DE`=dest screen addr).

- [ ] **Step 1: Write `src/game/ui.h.s`**

```
;;-----------------------------------------------------------------------------
;;  game/ui.h.s -- constants for the banked card art. Comment + EQU only.
;;-----------------------------------------------------------------------------
CARDS_BANK          = 0        ;; extra RAM bank cards.bin is seeded into
S_CARDS_FRAME_BYTES = 336      ;; S_CARDS_WIDTH(8) * S_CARDS_HEIGHT(42)
```

- [ ] **Step 2: Add the include and the buffer to `src/game/ui.s`**

Add near the other includes:

```
.include "game/ui.h.s"
```

In the `_DATA` section of `src/game/ui.s`, add a pinned buffer. Because it needs a fixed `-Wl-b` address it goes in its own area — add at the end of the file:

```
.area _CARD_BUF
_card_buf:: .ds S_CARDS_FRAME_BYTES
```

- [ ] **Step 3: Rewrite the head of `gc_draw_card`**

`gc_draw_card` currently starts (in `src/game/ui.s`):

```
gc_draw_card::
    ld (gc_draw_card_flags), a
    ld (gc_draw_card_dst), de
    and #CARD_ID_MASK
    ld hl, #_s_cards_00
    ld bc, #(S_CARDS_WIDTH*S_CARDS_HEIGHT)
gdcard_loop:
    or a
    jr z, gdcard_frame_found
    add hl, bc
    dec a
    jr gdcard_loop
gdcard_frame_found:
    ld c, #S_CARDS_WIDTH
    ld b, #S_CARDS_HEIGHT
    call cpct_drawSprite_asm
```

Replace everything from `and #CARD_ID_MASK` down to (and including) `gdcard_frame_found:` with a bank copy into `_card_buf`. The in-bank source address is `0x4000 + id*336`; `id` is 0..28 so `id*336` ≤ `0x24C0`, well inside the window. Compute `id*336` with a plain repeated-add loop (no `sys_util` multiply — those are 8×8):

```
gc_draw_card::
    ld (gc_draw_card_flags), a
    ld (gc_draw_card_dst), de

    ;; hl = id * S_CARDS_FRAME_BYTES
    ld hl, #0
    ld de, #S_CARDS_FRAME_BYTES
    ld a, (gc_draw_card_flags)
    and #CARD_ID_MASK
    or a
    jr z, gdc_off_done
gdc_off_loop:
    add hl, de
    dec a
    jr nz, gdc_off_loop
gdc_off_done:
    ld de, #0x4000
    add hl, de                        ;; hl = 0x4000 + id*336 (in-bank address)

    ld de, #_card_buf
    ld bc, #S_CARDS_FRAME_BYTES
    ld a, #CARDS_BANK
    call sys_mem_copy_from_bank

    ld hl, #_card_buf
    ld c, #S_CARDS_WIDTH
    ld b, #S_CARDS_HEIGHT
    call cpct_drawSprite_asm
```

Then continue with the existing upgrade-overlay tail of `gc_draw_card` unchanged, EXCEPT its overlay source also comes from the bank:

The tail currently is:

```
    ld a, (gc_draw_card_flags)
    and #CARD_UPGRADED_BIT
    ret z
    ld hl, #(_s_cards_00 + (S_CARDS_WIDTH*S_CARDS_HEIGHT*CARD_OVERLAY_FRAME))
    push hl
    pop bc
    ld de, (gc_draw_card_dst)
    ld__ixl #S_CARDS_WIDTH
    ld__ixh #S_CARDS_HEIGHT
    ld hl, #transparency_table
    jp cpct_drawSpriteMaskedAlignedTable_asm
```

Replace the `ld hl, #(_s_cards_00 + ...)` / `push hl` / `pop bc` with a bank copy of the overlay frame (`CARD_OVERLAY_FRAME` = `CARDS_COUNT` = 29, so it is the 30th 336-byte frame — cards.bin must therefore contain 30 frames; **confirm `cards.png` has 30 frames, not 29** — if it has 29, `CARD_OVERLAY_FRAME` points past the file and the overlay must move to its own tiny payload or be dropped). Assuming 30 frames:

```
    ld a, (gc_draw_card_flags)
    and #CARD_UPGRADED_BIT
    ret z
    ld hl, #(0x4000 + S_CARDS_FRAME_BYTES*CARD_OVERLAY_FRAME)
    ld de, #_card_buf
    ld bc, #S_CARDS_FRAME_BYTES
    ld a, #CARDS_BANK
    call sys_mem_copy_from_bank
    ld bc, #_card_buf
    ld de, (gc_draw_card_dst)
    ld__ixl #S_CARDS_WIDTH
    ld__ixh #S_CARDS_HEIGHT
    ld hl, #transparency_table
    jp cpct_drawSpriteMaskedAlignedTable_asm
```

- [ ] **Step 4: Add globls and the pin**

`src/globals.inc` — after `.globl gc_draw_card`:

```
.globl _card_buf
```

`cfg/build_config.mk` — in `Z80CCLINKARGS`, add a line after `-Wl-b_ENEMY_BUF=0xB120 \`:

```
                  -Wl-b_CARD_BUF=0xB4E0 \
```

- [ ] **Step 5: Check the frame count**

```bash
cd /config/workspace/DeckTower
python3 -c "s=open('src/assets/sprites/cards.bin','rb').read(); print(len(s), len(s)//336, 'frames')"
```

Expected: `9744 29 frames` OR `10080 30 frames`. If 29: the upgrade overlay frame does not exist in the payload — set `CARD_OVERLAY_FRAME` handling aside by making Step 3's tail `ret z`-only for now and note it for a follow-up (the overlay is cosmetic). If 30: proceed as written.

- [ ] **Step 6: Build**

```bash
cd /config/workspace/DeckTower && make cleanall && make 2>&1 | tail -20
grep -E "_CODE |CARDS.BIN|Added BIN file" obj/DeckTower.map obj/*.log 2>/dev/null
python3 /config/workspace/.claude/skills/cpc-screenshot/scripts/dsk_catalog_name.py DeckTower.dsk
```

Expected: clean link. `_CODE` size dropped by ~9744 bytes (from `0x7519` to about `0x5100`). `dsk_catalog_name.py` lists both `DECKTOWE.BIN` and `CARDS.BIN`.

- [ ] **Step 7: Emulator — the seed loop does not exist yet, so cards will be garbage. Confirm the build boots and everything ELSE renders**

Run the Task 1 Step 6 emulator commands. Expected: boots to the map (map art is still resident), navigable. Entering combat will show **garbled cards** (bank 0 holds boot garbage — the seed is Task 5). That is expected here.

- [ ] **Step 8: Commit (Tasks 3 + 4 together)**

```bash
cd /config/workspace/DeckTower
git add cfg/image_conversion.mk cfg/build_config.mk dsk/CARDS.BIN \
        src/game/ui.s src/game/ui.h.s src/globals.inc
git commit -m "feat(loader): cards.png -> CARDS.BIN on disc; gc_draw_card reads bank 0"
```

---

## Task 5: Seed loop + payload table — fill bank 0 with CARDS.BIN

**Files:**
- Modify: `src/sys/loader.s` (add `sl_seed_loop`, `sl_payload_table`, the CAS wrappers; call from `sys_loader_seed_banks`)
- Test: emulator — cards render correctly everywhere; temporary hex-dump of bank 0

**Interfaces:**
- Consumes: `CAS IN OPEN`/`DIRECT`/`CLOSE` (firmware, addresses in Global Constraints), `sys_mem_copy_to_bank`.
- Produces: after `sys_loader_seed_banks` returns, bank 0 offset 0 holds the full contents of `CARDS.BIN`.

- [ ] **Step 1: Add the seed loop to `src/sys/loader.s`**

Add after `sl_reconnect_amsdos`:

```
;;-----------------------------------------------------------------------------
;; sl_seed_loop (internal)
;;   Walk sl_payload_table. Each row: 12-byte AMSDOS filename, 1 byte bank,
;;   2 bytes dest offset in bank. A zero first byte ends the table.
;;   Modified: AF, BC, DE, HL, IX
;;-----------------------------------------------------------------------------
SL_ROW_BYTES = 15

sl_seed_loop:
    ld ix, #sl_payload_table
slsl_next:
    ld a, 0(ix)
    or a
    ret z                              ;; end of table

    ;; --- CAS IN OPEN ---
    push ix
    ld b, #12                          ;; filename field is fixed 12 chars,
                                       ;; trailing spaces are fine for AMSDOS
    push ix
    pop hl                             ;; hl -> filename
    ld de, #LOADER_HDRBUF_ADDR
    call 0xBC77                        ;; CAS IN OPEN
    jr nc, sl_disc_error               ;; carry clear = failed
    push bc                            ;; save logical length

    ;; --- CAS IN DIRECT to the staging buffer ---
    ld hl, #LOADER_STAGE_ADDR
    call 0xBC83                        ;; CAS IN DIRECT
    call 0xBC7A                        ;; CAS IN CLOSE

    ;; --- copy staging -> bank ---
    pop bc                             ;; bc = length
    pop ix                             ;; ix -> current row
    ld a, 12(ix)                       ;; bank
    ld l, 13(ix)
    ld h, 14(ix)                       ;; hl = dest offset
    ld de, #0x4000
    add hl, de
    ex de, hl                          ;; de = 0x4000 + offset (dest in bank)
    ld hl, #LOADER_STAGE_ADDR          ;; source (normal RAM, outside window)
    call sys_mem_copy_to_bank
    jr c, sl_disc_error

    ld de, #SL_ROW_BYTES
    add ix, de
    jr slsl_next

sl_disc_error:
    ld bc, #LOADER_GA_PORT
    ld a, #0x10
    out (c), a
    ld a, #0x4C                        ;; bright red border
    out (c), a
    di
slde_hang:
    halt
    jr slde_hang

;;  filename: 12 bytes, space-padded (AMSDOS 8.3 with the dot). bank: 1 byte.
;;  offset: 2 bytes little-endian.
sl_payload_table:
    .ascii "CARDS.BIN   "
    .db 0                              ;; bank 0
    .dw 0x0000                         ;; offset 0
    .db 0                              ;; terminator
```

- [ ] **Step 2: Call it**

```
sys_loader_seed_banks::
    call sl_blackout_palette
    call sl_probe_128k
    call sl_reconnect_amsdos
    call sl_seed_loop
    ret
```

- [ ] **Step 3: Build**

```bash
cd /config/workspace/DeckTower && make recode 2>&1 | tail -8
```

Expected: clean link.

- [ ] **Step 4: Emulator — cards must render correctly now**

```bash
cd /config/workspace/DeckTower
nohup /config/workspace/tools/1984/run.sh --headless --6128 --memory=128 \
  --disk-a=DeckTower.dsk --autostart=decktowe --pilot --pilot-replies-stderr \
  > /tmp/t5.log 2> /tmp/t5.err & disown
sleep 6
cd /config/workspace/.claude/skills/cpc-screenshot
PTY=$(sed -n 's/.*PTY: \(\/dev\/pts\/[0-9]*\).*/\1/p' /tmp/t5.err)
python3 scripts/pilot_ctl.py "$PTY" "wait quiet 40 4000" 40 -- "key-tap Space 6" 1 -- "wait quiet 40 3000" 30 -- "crop /tmp/t5.ppm 64 41 640 200 1" 3
python3 scripts/ppm2png.py /tmp/t5.ppm /tmp/t5.png --downsample-4to1
pkill -9 -f "1984-v0" || true
```

Expected: the combat screen renders a clean 5-card hand with correct card art (compare against `V.211` — same layout, same sprites). A wrong `id*336` offset shows as the wrong card or garbage, not a blank.

- [ ] **Step 5: Regression sweep**

Drive the emulator through map → combat → (win) → reward → market → rest → event → chest, screenshotting each, and confirm every screen that draws a card (`gc_draw_card`'s five callers: combat hand, market, rest, reward, chest) shows correct art. Use the pilot key sequences from the earlier regression runs in this project.

- [ ] **Step 6: Bank-content spot check (temporary debug)**

Temporarily add to `game_app_init` (`src/game/app.s`) a few lines that `sys_mem_copy_from_bank(0, 0, <scratch>, 16)` and draw the 16 bytes as hex via `sys_text` at a fixed screen position. Build, screenshot, confirm they match:

```bash
cd /config/workspace/DeckTower
python3 -c "print(' '.join(f'{b:02X}' for b in open('src/assets/sprites/cards.bin','rb').read(16)))"
```

Then revert the debug lines. (This is the hex-dump trick `CLAUDE.md` documents.)

- [ ] **Step 7: Bump version + deploy + commit**

```bash
cd /config/workspace/DeckTower
sed -i 's/ DECKTOWER V.211/ DECKTOWER V.212/' src/game/app.s
./code-server-compile.sh 2>&1 | grep -iE "Highest address|created 'DeckTower.dsk'"
git add src/sys/loader.s src/game/app.s
git commit -m "feat(loader): seed loop — CARDS.BIN into bank 0 at boot (V.212)"
```

- [ ] **Step 8: User confirms on the browser emulator** before proceeding to Task 6.

---

## Task 6: Verify the RAM win and update docs

**Files:**
- Modify: `TECH.md` (memory section), `CLAUDE.md` (architecture note)
- Test: `obj/DeckTower.map` math

- [ ] **Step 1: Measure**

```bash
cd /config/workspace/DeckTower && make recode >/dev/null 2>&1
grep -E "^_CODE |^_DATA |^_CODE_BOOT |Highest address" obj/DeckTower.map obj/DeckTower.bin.log
```

Expected: `_CODE` ~`0x5100` (was `0x7519`), `Highest address` ~`0x7A00` (was `0x82ED`), i.e. ~9.4 KB more free RAM before `0xA700`.

- [ ] **Step 2: Update `TECH.md`**

In the memory section, record the new figures and that `cards` now lives in bank 0, seeded by `src/sys/loader.s` from `CARDS.BIN` on the DSK.

- [ ] **Step 3: Update `CLAUDE.md`**

Add one line under Architecture: `src/sys/loader.s` seeds the 128K banks from disc at boot (before firmware is disabled); `cards` art is in bank 0, read per-frame into `_card_buf` by `gc_draw_card`.

- [ ] **Step 4: Commit**

```bash
cd /config/workspace/DeckTower
git add TECH.md CLAUDE.md
git commit -m "docs: record bank-0 cards migration and the new RAM margin"
```

---

## Phase 2 (follow-up tasks — same pattern, one commit per family)

Each of these repeats Task 3 (`.png` → `bin`) + Task 4 (call site reads from bank) + a new `sl_payload_table` row. They do NOT need new loader infrastructure.

## Task 7: `player` → bank 0

- `cfg/image_conversion.mk`: `player.png` → `SET_OUTPUT bin`.
- Pack `player.bin` (640 B) into `CARDS.BIN`'s bank at offset `0x2600` (right after cards' 9744 = `0x2610`; round to `0x2700`), OR give it its own `PLAYER.BIN` file and table row (simpler — one file, one row). Prefer its own file.
- `src/game/combat.s:911` (the player-sprite draw): copy 640 B from `PLAYER_BANK`/offset into a new pinned `_player_buf` (640 B at `0xB4E0 + 336 = 0xB630`; re-pin `_CARD_BUF` and `_PLAYER_BUF` consistently), then blit.
- `sl_payload_table` gains `"PLAYER.BIN  ", 0, <offset>`.
- Verify: player sprite draws in combat.

## Task 8: `nodes` + `pipes` → bank 1

- Both `.png` → `bin`. Concatenate into `BANK1.BIN` with a generated offsets include (`NODES_BANK_OFF`, `PIPES_BANK_OFF`), OR two files. With `enemies` also going to bank 1, one `BANK1.BIN` is cleaner — write a `cfg/bank1_pack.mk` that `cat`s `nodes.bin pipes.bin enemies.bin` and emits the offsets.
- `src/game/map.s:436` (nodes) and the connector draw: copy the one 72-B frame needed into a `_map_frame_buf`.
- `sl_payload_table` gains the `BANK1.BIN` row (bank 1, offset 0).
- Verify: map screen — node icons and connectors correct.

## Task 9: `enemies` → bank 1, retire the ZX7B packs

- `enemies.png` already outputs `bin` (`src/assets/sprites/enemies.bin`, 8000 B). Include it in `BANK1.BIN` at the generated offset.
- `src/game/combat.s` `gc_unpack_enemy` (currently ZX7B-decrunches `enemy_<id>_pack` into `_ENEMY_BUF`): replace with `sys_mem_copy_from_bank(1, ENEMIES_BANK_OFF + id*320, _ENEMY_BUF + slot*320, 320)`.
- Delete `cfg/compression.mk`'s per-frame enemy slicing + `ADD2PACK`/`PACKZX7B` for enemies, and the `enemy_*_pack` `.rel`s from the link. Keep `sys/compression.s` (still used by market/rest).
- Verify: combat — Level 1 enemy sprites (1- and 2-enemy fights) draw correctly.

## Task 10: `small_icons` → bank

- `small_icons.png` → `bin`. Own file `ICONS.BIN` or fold into bank 0's spare room.
- `src/game/combat.s:2197` / `combat.s:3352`: copy the needed frame into a small buffer before blit.
- Verify: combat HUD status badges.

## Task 11: Confirm `_CODE` fits below `0x4000`

- `make recode`, check `obj/DeckTower.map`: `_CODE` end should now be well under `0x4000` (~`0x3C00`).
- This unblocks code overlays (a separate future effort — see the spec's "out of scope" note). Record the final figure in `TECH.md`.
- Bump version, `./code-server-compile.sh`, commit.

---

## Self-Review

**Spec coverage:**
- Boot flow (blackout, reconnect, probe, seed loop) → Tasks 1, 2, 5. ✓
- DSK layout / asset pipeline → Tasks 3, 8, 9. ✓
- Bank allocation table → bank 0 in Tasks 3-7, bank 1 in Tasks 8-9. ✓
- In-game access (`card_buf`, per-family buffers) → Task 4, Tasks 7-10. ✓
- Build / no-hardcoded-addresses → Task 3 (symlink + generated `cards.bin`), Phase 2 (generated offset includes). ✓
- Error handling (64K halt, disc-error halt) → Task 2 Step 1, Task 5 Step 1. ✓
- Testing (emulator per phase, hex-dump, `.map` math) → every task's verify steps + Task 6. ✓
- Rollout phases → Tasks 3-6 (phase 1), Tasks 7-11 (phase 2/3). ✓

**Placeholder scan:** Task 4 Step 3 contains a deliberate "scratch note then the correct form" — the correct `gdc_off_loop` multiply is given in full; the implementer is told explicitly to use it and delete the note. Task 4 Step 5 and the overlay-frame handling have an explicit 29-vs-30-frame branch with concrete instructions for each. No bare "TODO"/"handle errors".

**Type consistency:** `sys_loader_seed_banks` (no args) — consistent Tasks 1/2/5. `_card_buf` / `_CARD_BUF` area / `-Wl-b_CARD_BUF` — consistent Task 4. `S_CARDS_FRAME_BYTES` = 336 used in Task 4 Steps 1/3. `sl_payload_table` row = 12+1+2 = 15 bytes = `SL_ROW_BYTES`, consistent Task 5 Step 1. `CARDS_BANK` = 0 consistent. Firmware addresses (`0xBCCE`, `0xBC77`, `0xBC83`, `0xBC7A`) consistent with Global Constraints.
