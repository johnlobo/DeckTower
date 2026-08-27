# DeckTower Custom Disc Loader Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace DeckTower's single-pass AMSDOS boot with a two-stage disc loader (tiny bootstrap + the real game as a second file) so total game content is no longer capped by the ~0xA700 single-load ceiling.

**Architecture:** Two independently-built binaries share one `.dsk`. A new, minimal sub-project (`DeckTower/loader/`) compiles to a tiny AMSDOS-autorun binary that keeps CPC firmware enabled and uses the firmware Cassette Manager jumpblock (`CAS_IN_OPEN`/`CAS_IN_DIRECT`/`CAS_IN_CLOSE` — AMSDOS transparently redirects these to disc) to read a second file, `GAME.BIN`, into RAM at a fixed address, then jumps to it. `GAME.BIN` is today's DeckTower build, unmodified except that it no longer needs to be the disc's autorun file. The loader's own firmware-call register convention is NOT verified from documentation in this plan — Task 3 is a dedicated spike to confirm it empirically in an emulator before anything real depends on it.

**Tech Stack:** Z80 assembly (sdasz80/sdcc via the CPCtelera build pipeline), CPCtelera's existing `iDSK`-based `DSKFILESDIR` mechanism (already wired in `DeckTower/cfg/build_config.mk:73`, `DSKFILESDIR := dsk`), the `1984` emulator (via the `cpc-screenshot` skill) for visual verification at every step.

**Spec:** No prior formal spec existed for this feature. The working spec is `DeckTower/TECH.md` lines 94-117 (banking/loader analysis, written 2026-08-20) plus the Global Constraints below, both grounded in the conversation that produced this plan (measured: DeckTower's current single-load margin is 1028 bytes before the 0xA6FF ceiling, as of V.200 — see the `project-decktower-memory-budget` memory).

## Global Constraints

- No `.cdt` target — `cpc2cdt` is known-broken for DeckTower binaries (false-positive PLUS3DOS header match, see `DeckTower/CLAUDE.md`'s "No `.cdt` target" note). DSK/SNA only, same as today.
- The loader binary must stay small enough to build under DeckTower's own existing ~1KB single-load margin with room to spare — it must never grow game logic into itself.
- `GAME.BIN`'s own code is unchanged by this plan except for one thing: it must stop being the disc's autorun program (that becomes the loader's job).
- Firmware jumpblock addresses and calling convention used below (`&BC77`/`&BC7D`/`&BC80`) are the standard, widely-documented CPC firmware Cassette Manager entry points, but the exact register/buffer conventions have not been verified against a running emulator in this session — Task 3 exists specifically to confirm or correct them before Task 4 depends on them.
- Every task ends with a visual, screenshotted check in the emulator (via the `cpc-screenshot` skill) — no task is "done" on `make` succeeding alone.

---

### Task 1: Scaffold the standalone loader project

**Files:**
- Create: `DeckTower/loader/cfg/build_config.mk` (copied and trimmed from `DeckTower/cfg/build_config.mk`)
- Create: `DeckTower/loader/Makefile` (copied from `DeckTower/Makefile`, only `PROJNAME` changes)
- Create: `DeckTower/loader/src/main.s`
- Create: `DeckTower/loader/src/globals.inc`

**Interfaces:**
- Produces: a standalone `DeckTower/loader/Loader.dsk` that boots directly to a visible on-screen message. No other task depends on any exported symbol from this one yet — it only proves the scaffolding builds and boots.

- [ ] **Step 1: Copy the project skeleton**

```bash
cd /config/workspace/DeckTower
mkdir -p loader/src loader/cfg loader/assets
cp cfg/build_config.mk loader/cfg/build_config.mk
cp Makefile loader/Makefile
```

- [ ] **Step 2: Trim `loader/cfg/build_config.mk`**

Open `loader/cfg/build_config.mk` and change:
- `PROJNAME` → `DeckTowerLoader`
- Remove every line referencing `game/`, `sys/bytecode`, `sys/render`, `sys/text`, `sys/array`, `sys/input`, `sys/messages` compilation (the loader needs none of DeckTower's game systems — only `cpctelera.lib` itself, linked automatically by every CPCtelera project's `Z80CCLINKARGS`).
- Leave `DSKFILESDIR := dsk` as-is — this plan reuses it in Task 2.

- [ ] **Step 3: Write `loader/src/globals.inc`**

```
;; No shared symbols yet — the loader has no dependency on DeckTower's
;; sys/game modules. This file exists because CPCtelera's build_config.mk
;; expects every project to have one.
```

- [ ] **Step 4: Write `loader/src/main.s`**

```z80
.include "cpctelera.h.s"
.include "globals.inc"

;; Loader entry point. Keeps firmware ENABLED (unlike DeckTower's own
;; main.s, which calls sys_system_disable_firmware) — this program's whole
;; job depends on firmware Cassette Manager calls working, see TECH.md.
_main::
   di
   ld sp, #0xC000        ;; safe stack, well below any RAM this tiny loader uses
   ei

   call cpct_setVideoMode_asm  ;; mode is read from A, set below
   ; (cpct_setVideoMode_asm takes mode in A per CPCtelera convention)

   ld a, #1
   call cpct_setVideoMode_asm

   ld hl, #loader_msg
   ld de, #0xC000
   ; Draw text is out of scope for this trivial first boot check — instead
   ; fill the screen with a solid colour so success is visually obvious
   ; without needing the font system (which this project doesn't link).
   ld bc, #16000
   ld a, #0xFF            ;; pen 1 solid pattern in mode 1 firmware default palette
fill_loop:
   ld (hl), a
   inc hl
   dec bc
   ld a, b
   or c
   jr nz, fill_loop

halt_loop:
   halt
   jr halt_loop

loader_msg:
   .asciz "LOADER OK"
```

- [ ] **Step 5: Build and boot it**

```bash
cd /config/workspace/DeckTower/loader
export CPCT_PATH=/config/workspace/cpctelera/cpctelera
make
```

Expected: `Loader.dsk`/`DeckTowerLoader.dsk` and `.sna` produced with no link errors.

- [ ] **Step 6: Screenshot-verify boot**

Use the `cpc-screenshot` skill against `loader/DeckTowerLoader.dsk` (or `.sna`). Expected: a solid-colour screen (not black, not garbage) — confirms the loader project boots on its own, independent of DeckTower's real game code.

- [ ] **Step 7: Commit**

```bash
cd /config/workspace/DeckTower
git add loader/
git commit -m "feat: scaffold standalone disc-loader sub-project"
```

---

### Task 2: Add a second file to the loader's disc and confirm it's really there

**Files:**
- Create: `DeckTower/loader/dsk/TEST.BIN`
- Modify: none (this task only proves the existing `DSKFILESDIR` mechanism — `loader/cfg/build_config.mk`'s inherited `DSKFILESDIR := dsk` — actually adds a second, independent file to the disc image)

**Interfaces:**
- Produces: confirmation that `loader/dsk/*` files land on the built `.dsk` as separate AMSDOS catalog entries, verified via `iDSK`'s own catalog listing — this is the file-layout precondition Task 3's firmware read depends on.

- [ ] **Step 1: Create a small, easily-recognizable test payload**

```bash
mkdir -p /config/workspace/DeckTower/loader/dsk
printf 'HELLO-DISC-LOADER-TEST-0123456789' > /config/workspace/DeckTower/loader/dsk/TEST.BIN
```

- [ ] **Step 2: Rebuild and inspect the resulting DSK's catalog**

```bash
cd /config/workspace/DeckTower/loader
make clean && make
/config/workspace/cpctelera/cpctelera/tools/iDSK-0.13/bin/iDSK DeckTowerLoader.dsk -l
```

Expected output: a catalog listing two entries — the loader's own auto-run binary (`DECKTOW.BIN` or similar, whatever `PROJNAME` produced) and `TEST.BIN`, each with a nonzero size.

- [ ] **Step 3: Confirm `TEST.BIN`'s size and header on disc**

```bash
/config/workspace/cpctelera/cpctelera/tools/iDSK-0.13/bin/iDSK DeckTowerLoader.dsk -e TEST.BIN -o /tmp/extracted_test.bin
od -c /tmp/extracted_test.bin | head -5
```

Expected: the extracted bytes round-trip back to `HELLO-DISC-LOADER-TEST-0123456789` (possibly with a 128-byte AMSDOS header prepended — note whether `-e` strips it or not; this tells you whether the firmware's own `CAS_IN_OPEN` will see a header too, which Task 3 needs to know).

- [ ] **Step 4: Commit**

```bash
cd /config/workspace/DeckTower
git add loader/dsk/TEST.BIN
git commit -m "test: add second disc file to prove DSKFILESDIR multi-file layout"
```

---

### Task 3: Firmware read spike — read TEST.BIN into RAM and display it (the risky part)

**Files:**
- Modify: `DeckTower/loader/src/main.s`

**Interfaces:**
- Consumes: `loader/dsk/TEST.BIN` from Task 2 (34 bytes, known ASCII content).
- Produces: a confirmed, working firmware calling convention for `CAS_IN_OPEN`/`CAS_IN_DIRECT`/`CAS_IN_CLOSE` — written back into this plan's own "Confirmed firmware convention" note (Step 5 below) so Task 4 can rely on it without re-deriving it.

This is the task most likely to need iteration — the code below is a best-effort starting point using the standard, widely-documented CPC firmware Cassette Manager jumpblock addresses (`&BC77`/`&BC7D`/`&BC80`), not a verified-working example. Treat every register/buffer assumption in Step 1 as a hypothesis the screenshot in Step 3 either confirms or falsifies.

- [ ] **Step 1: Write the read-and-display attempt**

Replace the fill-loop body of `_main` (keep the `di`/stack/`ei`/video-mode setup from Task 1) with:

```z80
_main::
   di
   ld sp, #0xC000
   ei
   ld a, #1
   call cpct_setVideoMode_asm

   ;; --- Firmware Cassette Manager read spike ---
   ld hl, #test_filename
   call 0xBC77             ;; CAS_IN_OPEN
   jr c, open_failed

   ld hl, #read_buffer
   call 0xBC7D              ;; CAS_IN_DIRECT — reads remaining file bytes to HL

   call 0xBC80              ;; CAS_IN_CLOSE

   ;; Visual proof: colour the screen GREEN-ish (mode 1, any non-zero fill)
   ;; if we got this far without carry set on open. This does not yet prove
   ;; the bytes are CORRECT — only that CAS_IN_OPEN didn't error out.
   ld hl, #0xC000
   ld bc, #16000
   ld a, #0xFF
success_fill:
   ld (hl), a
   inc hl
   dec bc
   ld a, b
   or c
   jr nz, success_fill
   jr halt_loop

open_failed:
   ;; Visual proof of FAILURE: leave screen at its post-boot default
   ;; (do nothing) so success/failure are visually distinguishable.
halt_loop:
   halt
   jr halt_loop

test_filename:
   .asciz "TEST.BIN"

.area _DATA
read_buffer:
   .ds 64                  ;; TEST.BIN is 34 bytes — 64-byte buffer is headroom
```

- [ ] **Step 2: Build**

```bash
cd /config/workspace/DeckTower/loader
make clean && make
```

- [ ] **Step 3: Screenshot-verify**

Use the `cpc-screenshot` skill. Two possible outcomes:
- **Screen fills solid** → `CAS_IN_OPEN` returned no carry (didn't error). This does NOT yet prove `read_buffer` holds the right bytes — proceed to Step 4.
- **Screen stays at boot default** → `CAS_IN_OPEN` set carry (failed). Most likely cause: the filename buffer format is wrong (try upper-case, try space-padding to 8.3 format `"TEST    BIN"` instead of a dotted name, or check whether `iDSK`'s stored catalog name has trailing spaces that need to match exactly). Fix and re-run Step 2-3 until the screen fills.

- [ ] **Step 4: Once Step 3's screen fills, verify the ACTUAL bytes read are correct**

Add a byte-compare loop before the success fill (still in `_main`, replacing the unconditional `success_fill` jump):

```z80
   ;; Verify read_buffer starts with 'H' 'E' 'L' 'L' 'O' before declaring success
   ld hl, #read_buffer
   ld a, (hl)
   cp #'H'
   jr nz, open_failed
   inc hl
   ld a, (hl)
   cp #'E'
   jr nz, open_failed
```

Rebuild, re-screenshot. Expected: screen still fills solid (bytes matched) — if it now shows the failure state instead, `CAS_IN_DIRECT`'s target address or length handling is wrong (common cause: the routine may expect the target address in a different register, or may require `DE` set to the byte count from `CAS_IN_OPEN`'s own return value instead of reading until EOF automatically) — consult a CPC firmware reference (the "Cassette Manager" chapter of any Amstrad CPC firmware guide, e.g. the CPCWiki-hosted firmware documentation) to correct the convention, since this is exactly the kind of detail that varies between summarized recollections and the real ROM behaviour.

- [ ] **Step 5: Record the confirmed convention**

Once Step 4 passes, edit this plan file's own text right here to replace this paragraph with the ACTUAL confirmed register conventions for `CAS_IN_OPEN`/`CAS_IN_DIRECT`/`CAS_IN_CLOSE` (filename buffer format, whether `CAS_IN_DIRECT` needs an explicit length, what it left in `HL`/`DE`/`A` on return) — Task 4 depends on this being accurate, not assumed.

- [ ] **Step 6: Commit**

```bash
cd /config/workspace/DeckTower
git add loader/src/main.s docs/superpowers/plans/2026-08-27-disc-loader.md
git commit -m "spike: confirm firmware CAS_IN_* calling convention for disc reads"
```

---

### Task 4: Load and boot the real DeckTower game through the loader

**Files:**
- Create: `DeckTower/loader/dsk/GAME.BIN` (generated, not hand-written — see Step 1)
- Modify: `DeckTower/loader/src/main.s`
- Modify: `DeckTower/Makefile` (add a target that copies the built game binary into `loader/dsk/GAME.BIN`)

**Interfaces:**
- Consumes: the confirmed `CAS_IN_OPEN`/`CAS_IN_DIRECT`/`CAS_IN_CLOSE` convention recorded in Task 3 Step 5; DeckTower's own `obj/DeckTower.bin` and `obj/DeckTower.bin.log` (already produced by `make` in `DeckTower/`, per `cfg/build_config.mk:101`'s `BINFILE`).
- Produces: `loader/DeckTowerLoader.dsk` that fully boots into a playable DeckTower map screen — the end-to-end proof this whole plan exists to deliver.

- [ ] **Step 1: Generate `GAME.BIN` and learn its real load address**

```bash
cd /config/workspace/DeckTower
make cleanall && make
cat obj/DeckTower.bin.log   # confirm "Highest address" and that build succeeded
cp obj/DeckTower.bin loader/dsk/GAME.BIN
```

`DeckTower.bin` already starts at `Z80CODELOC = 0x0300` (see `cfg/build_config.mk:62`) — this plan does NOT change that address. The loader just needs to know to place these bytes at `0x0300` and jump to `_main`'s real address, both of which are already fixed and unchanged by this whole effort.

- [ ] **Step 2: Find DeckTower's real entry address**

```bash
grep "_main" /config/workspace/DeckTower/obj/DeckTower.map | head -3
```

Note the hex address printed — call it `GAME_ENTRY` below (do not hardcode a guessed value; use exactly what this command prints, since it will differ from any placeholder).

- [ ] **Step 3: Update the loader to load and jump into it**

Replace Task 3's spike body in `loader/src/main.s` with the real load, using whatever convention Task 3 Step 5 confirmed (this uses the same `CAS_IN_OPEN`/`CAS_IN_DIRECT`/`CAS_IN_CLOSE` shape as the spike, just targeting `0x0300` instead of `read_buffer`, and jumping instead of halting):

```z80
_main::
   di
   ld sp, #0xC000
   ei

   ld hl, #game_filename
   call 0xBC77              ;; CAS_IN_OPEN — same convention Task 3 confirmed
   jr c, load_failed

   ld hl, #0x0300            ;; DeckTower's real Z80CODELOC — must match
                              ;; cfg/build_config.mk:62 exactly
   call 0xBC7D               ;; CAS_IN_DIRECT

   call 0xBC80               ;; CAS_IN_CLOSE

   ;; sys_system_disable_firmware runs inside DeckTower's own main.s right
   ;; after this jump — nothing here needs to touch firmware state itself.
   jp 0x0300                 ;; replace with the exact address grep'd in Step 2
                              ;; if _main does not resolve to Z80CODELOC itself

load_failed:
   halt
   jr load_failed

game_filename:
   .asciz "GAME.BIN"
```

Note: if Step 2's `_main` address differs from `0x0300` (likely, since `_main` is a symbol placed after the fixed `.org 0x100` transparency table and other early `.area _ABS` content in `DeckTower/src/main.s`), use that exact grep'd address for the final `jp`, not `0x0300`.

- [ ] **Step 4: Wire the copy step into the main Makefile so it's not a manual step going forward**

Add to `DeckTower/Makefile` (after the existing `include $(CPCT_PATH)/cfg/global_main_makefile.mk` line):

```makefile
.PHONY: loader-dsk
loader-dsk: all
	cp obj/DeckTower.bin loader/dsk/GAME.BIN
	$(MAKE) -C loader
```

- [ ] **Step 5: Build the full chain**

```bash
cd /config/workspace/DeckTower
make loader-dsk
```

- [ ] **Step 6: Screenshot-verify full boot**

Use the `cpc-screenshot` skill against `loader/DeckTowerLoader.dsk`, driving it the same way the skill already knows to drive `DeckTower.dsk` (map screen should appear). Expected: the DeckTower map screen renders exactly as it does booting `DeckTower.dsk` directly today — proof the loader chain is transparent to the actual game.

- [ ] **Step 7: Commit**

```bash
cd /config/workspace/DeckTower
git add loader/src/main.s loader/dsk/GAME.BIN Makefile
git commit -m "feat: boot DeckTower through the two-stage disc loader end-to-end"
```

---

### Task 5: Make it the real build path, keep a fallback, document it

**Files:**
- Modify: `DeckTower/CLAUDE.md`
- Modify: `DeckTower/TECH.md`
- Modify: `DeckTower/code-server-compile.sh` (per `CLAUDE.md`'s existing "bump version + sync" workflow, this script is what actually ships builds — see `CLAUDE.md:27`)

**Interfaces:**
- Produces: `loader-dsk` becomes the shipped build; the legacy single-binary `DeckTower.dsk` target stays available under its current name for fallback/comparison, unchanged.

- [ ] **Step 1: Update `code-server-compile.sh` to ship the loader build**

Read the current script first:

```bash
cat /config/workspace/DeckTower/code-server-compile.sh
```

Change whatever line currently does `make recode && cp DeckTower.dsk ../../www/gamez` to instead run `make loader-dsk && cp loader/DeckTowerLoader.dsk ../../www/gamez/DeckTower.dsk` (keep the shipped filename stable so nothing downstream breaks).

- [ ] **Step 2: Document the boot chain in `TECH.md`**

Append a new subsection right after the existing banking analysis (after line 117) recording: the two-file disc layout (`DeckTowerLoader.bin` autorun + `GAME.BIN` payload), the confirmed firmware convention from Task 3 Step 5 (copy it verbatim, don't re-summarize it lossily), and the fixed addresses (`Z80CODELOC=0x0300`, the real `_main` address from Task 4 Step 2) that must stay in sync between `DeckTower/cfg/build_config.mk` and `loader/src/main.s` if either ever changes.

- [ ] **Step 3: Note the new ceiling in `CLAUDE.md`**

Add a line noting that with the loader in place, `GAME.BIN`'s size is no longer bounded by the single-load `0xA6FF` ceiling — only by total RAM (`0xC000` screen start minus stack minus `GAME.BIN`'s own `0x0300` start). This directly unblocks the original combat-background-image use case that motivated this whole plan.

- [ ] **Step 4: Verify the fallback path still works**

```bash
cd /config/workspace/DeckTower
make cleanall && make
```

Expected: the legacy single-file `DeckTower.dsk` still builds and boots exactly as before — this plan is additive, not a replacement, until there's real confidence in the loader path.

- [ ] **Step 5: Commit**

```bash
cd /config/workspace/DeckTower
git add CLAUDE.md TECH.md code-server-compile.sh
git commit -m "docs: document the two-stage disc loader and switch shipped build to it"
```
