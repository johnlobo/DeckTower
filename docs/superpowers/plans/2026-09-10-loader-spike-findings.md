# Loader spike findings (2026-09-10, branch spike/loader-cas-in, discarded)

Feasibility probe for the disc-loader design. Question: can `_main`, while
firmware is still alive (before `sys_system_disable_firmware`), read a file
off the DSK via the firmware Cassette Manager and seed a 128K bank with it?

## Test environment

`1984` emulator, `--6128 --memory=128`, AMSDOS ROM present and working.
Reference-accurate: MC START PROGRAM semantics behave like real hardware.

## RESOLVED (2026-09-11, second round)

**The simple single-binary approach WORKS.** Spike went full green (red
screen = 0xFF success fill):

- `KL INIT BACK` (#BCCE) with `C=7` (AMSDOS ROM), `DE=#0040`,
  `HL=#ABFF` reconnects AMSDOS from a RUN"-launched binary. AMSDOS then
  sits at #A700-#ABFF as usual.
- Firmware `CAS IN OPEN` (#BC77, B=namelen, HL=name, DE=2K buffer) /
  `CAS IN DIRECT` (#BC83, HL=dest) / `CAS IN CLOSE` (#BC7A) then read
  TEST.BIN off the DSK correctly.
- `sys_mem_copy_to_bank` then `sys_mem_copy_from_bank` round-trip through
  extra bank 0 verified on 1984 128K: wrote the 256-byte pattern to the
  bank, ZEROED it in normal RAM, read it back from the bank -> pattern
  intact. Real independent banking confirmed.

Verified on 1984. Pending: user confirms the same red screen on the
browser emulator on the VPS.

Register conventions (SOFT968, verbatim):
- CAS IN OPEN #BC77 -- entry B=filename length, HL=filename addr,
  DE=2K buffer addr. Exit carry set = ok; HL=header buf, DE=data addr
  (from header), BC=file length, A=type. Buffer stays in use until
  CLOSE/ABANDON, may live anywhere.
- CAS IN DIRECT #BC83 -- entry HL=address to load the whole file at.
- CAS IN CLOSE #BC7A -- no entry conditions. Turns the drive motor off.
- KL INIT BACK #BCCE -- entry C=ROM select (7=AMSDOS/6128), DE=lowest
  usable RAM byte, HL=highest. Exit DE/HL = new pool bounds, AF+B corrupt.

Original probe finding (why reconnection is needed):

## Findings (round 1)

1. **BASIC-context disc reads work.** `LOAD"test.bin",&8000` from the BASIC
   prompt read the correct bytes (verified via `PEEK`). AMSDOS's CAS
   jumpblock hooks (&BC77 etc.) ARE patched to disc at the BASIC prompt.

2. **Disc reads from a RUN'd binary do NOT work as-is.** After
   `RUN"decktowe`, a `CALL &BC77` (CAS IN OPEN) from `_main` lands in the
   **cassette ROM** — screen shows "Press PLAY then any key:". BASIC's
   `RUN"` of a binary goes through MC START PROGRAM, which resets the
   firmware jumpblock to defaults (cassette). The loaded program inherits
   cassette CAS vectors, not disc.

3. **A naive `KL ROM WALK` (&BCC8, DE=&0040 / HL=&A67F) did not restore
   the disc hooks.** Same cassette prompt. The correct AMSDOS reconnection
   sequence needs firmware-reference-level work (preserve AMSDOS's &A700
   workspace, re-init ROM 7 properly) — not a one-liner.

4. **Banking round-trip UNVERIFIED.** The probe was blocked at step 2
   before it could test `sys_mem_copy_to_bank` / `sys_mem_copy_from_bank`
   on real 128K. Still an open feasibility question.

## Implication for the design

The "simple single-binary, seed banks from `_main`" approach is NOT free.
It requires one of:

- **A. Correct AMSDOS reconnection** (~15-30 lines, known pattern). Keeps
  using firmware CAS — gets DSK format / sector interleave / multi-file
  catalog handling for free. Needs a focused follow-up to nail the exact
  sequence.
- **B. Raw FDC sector reads.** Bypass firmware entirely. ~300-400 bytes,
  deterministic, no reconnection problem, but needs a DSK sector map and
  is more code. What serious CPC disc loaders use.
- **C. BASIC bootstrap.** DSK autoruns a tiny BASIC program that LOADs
  payloads from BASIC context (CAS works there) + calls a bank-seed
  helper, then CALLs the game. Awkward for banking, fragile.

**Recommendation: A.** Least code, reuses firmware's DSK handling. Next
step: a focused spike to get the reconnection sequence working (firmware
guide PDF saved locally; or copy a known-good reference disc loader), then
re-run the bank round-trip test that finding 4 left open.

## Saved reference

Amstrad CPC Firmware Guide (Bob Taylor / Thomas Defoe 1992) PDF fetched to
the tool-results cache during the spike — has KL INIT BACK / KL ROM WALK /
CAS IN * conventions.
