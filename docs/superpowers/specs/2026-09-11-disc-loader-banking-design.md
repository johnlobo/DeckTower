# DeckTower disc loader + 128K asset banking — design

Status: approved design, ready for implementation plan.
Supersedes the three `2026-08-27-disc-loader*.md` drafts (stale addresses,
two-stage CORE.BIN architecture we don't need). Feasibility validated by
the spike recorded in `2026-09-10-loader-spike-findings.md`.

## Context

DeckTower is running out of conventional RAM. Current `.map`: `_CODE`
0x0300–0x7818 (29977 B), `_DATA` 0x7819–0x81B5, `_CODE_BOOT` 0x81B6–0x82ED,
free 0x82EE–0xA6FF (~9.2 KB). **49% of `_CODE` is uncompressed sprite data**
(14.7 KB); `cards` alone is 9744 B (33% of `_CODE`).

The machine has 64 KB of extra RAM (four 16 KB banks) reachable through the
0x4000–0x7FFF window via port 0x7F00. `src/sys/mem.s` already implements the
safe access primitives (`sys_mem_copy_to_bank` / `sys_mem_copy_from_bank`,
delegating to a 19-byte stub at 0x0200 so calling code may live inside the
window). They are unused today.

Blocker resolved by the spike: the single-load AMSDOS boot puts the whole
image in 0x0100–0x82ED, so there is nothing to gain from banks without a
way to load more files off the disc at runtime. `RUN"` launches the game
via MC START PROGRAM, which shuts down AMSDOS — firmware `CAS IN *` then
points at the cassette ROM. **`KL INIT BACK` (#BCCE, C=7) reconnects
AMSDOS**, after which firmware disc reads and the 128K banking round-trip
both work (verified on 1984 and on the browser emulator).

Goal: move `cards` (then the other sprite blobs) out of the resident image
into extra banks, seeded from disc at boot. Net effect: +~14 KB of
conventional RAM, `_CODE` drops to ~15 KB (fits entirely below 0x4000,
which unblocks code overlays later — out of scope here). No change to game
logic.

Decisions taken: assume 128K (no monolithic fallback build — git keeps
V.211); black screen during the ~1–2 s seed; go straight to the banked
build.

## Architecture

### Boot flow

New module `src/sys/loader.s` (`.area _CODE_BOOT`). `_main` calls
`sys_loader_seed_banks` as its first action, before
`sys_system_disable_firmware`:

```
sys_loader_seed_banks:
    1. blackout: set all 16 pens to hardware black via the Gate Array
       (OUT &7Fxx). VRAM churn during staging is then invisible.
    2. KL INIT BACK  —  C=7, DE=#0040, HL=#ABFF   (reconnect AMSDOS;
       it re-reserves #A700–#ABFF as usual)
    3. 128K probe (save/restore one byte at 0x4000, see Error handling).
       On 64K: red border + HALT.
    4. sys_mem_init  (installs the 0x0200 stub; plain LDIR, safe here)
    5. for each row of the payload table {filename, bank, dest_offset}:
         CAS IN OPEN   filename, B=len, HL=name, DE=HDRBUF (2 KB @ 0xF800)
             carry clear -> red border + HALT
         BC := logical length returned by OPEN
         CAS IN DIRECT  HL=0xC000            (staging: 14 KB of screen RAM)
         CAS IN CLOSE                          (also stops the drive motor)
         sys_mem_copy_to_bank(bank, dest_offset, length)   ; 0xC000 -> bank
    6. return.  _main continues: sys_system_disable_firmware,
       cpct_setVideoMode, game_app_init (which loads _g_palette0, so the
       black pens are replaced before anything is drawn).
```

Staging layout during the seed (nothing is drawn yet):
- `HDRBUF` = 0xF800–0xFFFF (last 2 KB of screen RAM) — CAS IN OPEN's header
  record buffer.
- file body = 0xC000–0xF7FF (14 KB) — CAS IN DIRECT target.
- **Payload ceiling: 14 KB per file.** Current largest is `enemies` at
  8000 B. If a future payload exceeds 14 KB it must be split into two
  files at asset-generation time (documented, not built now).

Both staging regions are outside 0x4000–0x7FFF, so `sys_mem_copy_to_bank`
(which requires its `HL` source out of the window) is happy.

### Payload table and the no-hardcoded-address contract

`loader.s` holds one table, the single source of truth for what goes where:

```
payload_table:
    ;; filename            bank  offset
    .db "CARDS.BIN",0  ;   0     0x0000        (9744 B)
    .db "BANK1.BIN",0  ;   1     0x0000        (enemies 8000 + nodes 576 + pipes 504)
    ;; BANK2.BIN … added when market/rest art moves
```

Offsets *within* a multi-asset `.bin` (e.g. where `nodes` starts inside
`BANK1.BIN`) are emitted by the packing step as assembler constants in a
generated include — never hand-maintained. The in-bank base of each asset
family becomes a link-time constant the game code uses
(`CARDS_BANK` / `NODES_BANK_OFFSET` / …).

### Bank allocation

| Bank | Contents | Bytes |
|---|---|---:|
| 0 | `cards` (9744) + `player` (640) | 10384 |
| 1 | `enemies` 25 frames (8000) + `nodes` (576) + `pipes` (504) | 9080 |
| 2 | market / rest / chest / event art + backgrounds | future |
| 3 | Arkos music + SFX | reserved |

Stays resident (used on every screen, not worth banking — ~1.2 KB total):
`font_chars_0`, `small_numbers`, `topbar_icons`, `arrow`, `g_palette0`.

### In-game asset access

One resident buffer per family, pinned with `-Wl-b` alongside `_SCRATCH`
(0xAC00) / `_ENEMY_BUF` (0xB120) — recompute the chain's addresses if a
buffer is inserted (the adjacency is hard-coded, see
`cfg/build_config.mk`).

- `card_buf` — 336 B (S_CARDS_WIDTH 8 × S_CARDS_HEIGHT 42). `gc_draw_card`
  (`src/game/ui.s`, already extracted) gains a first step:
  `sys_mem_copy_from_bank(CARDS_BANK, id*336, card_buf, 336)`, then the
  existing blit runs on `card_buf`. Its six callers are unchanged.
- `player` (640 B), `nodes` / `pipes` (one 72-B frame buffer each),
  `small_icons` (per-frame): same pattern at their single call sites
  (`combat.s:911`, `map.s:436`, `map.s` connectors, `combat.s` HUD).
- `enemies`: already unpacked per-slot into `_ENEMY_BUF` by
  `gc_unpack_enemy`; it changes from "ZX7B-decrunch from a resident pack"
  to "`sys_mem_copy_from_bank` the raw 320-B frame from BANK1". The
  per-frame ZX7B packs (`enemy_*_pack`) and `sys_compression` usage for
  them go away.

Cost (measured in the spike): `sys_mem_copy_from_bank` of 336 B ≈ 7400
T-states. A full 5-card hand redraw ≈ 37000 T ≈ 0.46 frame, and only on
selection change / turn start, never per frame. Fallback if it ever bites:
cache the whole hand (5×336 = 1680 B) in one copy at turn start and blit
from the cache. Not built unless measurement shows a need.

### Build / tooling

- `cfg/image_conversion.mk`: `cards.png` (then `player`/`nodes`/`pipes`/
  `small_icons`) switch from `SET_OUTPUT c` to `SET_OUTPUT bin`, same as
  `rest.png`/`market.png`/`enemies.png` already do.
- A new `cfg` step packs the per-family `.bin`s into `CARDS.BIN` /
  `BANK1.BIN` / … and emits `obj/.../bank_offsets.h.s` (family → in-bank
  offset constants). `BIN2C`-leak gotcha (per project memory): the
  intermediate slices must live under `obj/`.
- `DSKFILESDIR := dsk` already wired; the packed `.bin`s are added to the
  DSK as separate catalog entries (`iDSK -i ... -t 1`).
- `code-server-compile.sh` unchanged (still copies `DeckTower.dsk`).
- No monolithic target. `make` produces the banked build.

## Components

| Unit | Responsibility | Depends on |
|---|---|---|
| `src/sys/loader.s` | AMSDOS reconnect, 128K probe, the seed loop, the payload table | firmware CAS/KL entries, `sys_mem_init`, `sys_mem_copy_to_bank` |
| `src/main.s` | call `sys_loader_seed_banks` first in `_main` | loader |
| `src/game/ui.s` `gc_draw_card` | copy card frame from bank before blit | `sys_mem_copy_from_bank`, `CARDS_BANK` |
| `src/game/map.s` / `combat.s` call sites | copy their frame from bank before blit | `sys_mem_copy_from_bank`, bank-offset constants |
| `cfg` packing step | build `BANK*.BIN`, emit offset constants | asset `.bin`s |
| `src/sys/mem.s` | (unchanged primitives) optionally fix `sys_mem_detect` | — |

## Error handling

- **64K machine**: the loader's inline probe (save byte at 0x4000 → write
  0xAA there → stub-copy a 0x55 byte into bank 0 at that same window
  address → read 0x4000 back: 0xAA ⇒ independent bank ⇒ 128K; 0x55 ⇒ 64K
  alias → restore the saved byte). On 64K: set the border red, `HALT`.
  DeckTower requires 128K; there is no degraded mode.
- **`KL INIT BACK` or any `CAS IN OPEN` fails** (missing file, bad disc):
  border red, `HALT`. These are unrecoverable at boot.
- **Related cleanup** (nice-to-have, not required): `sys_mem_detect` is
  currently a documented no-op. Its docstring already describes the
  correct in-window save/restore probe; the loader's inline probe is that
  algorithm. Folding one into the other is optional follow-up.

## Testing

Per rollout phase, in the emulator via the `cpc-screenshot` skill and on
the browser emulator:

1. **Boot reaches the map** — black screen for ~1–2 s, then the normal map
   screen. Regression: mapa → combate → recompensa → mercado → descanso →
   evento → cofre, all render as V.211.
2. **Card sprites** — every one of the 29 card frames draws correctly in
   hand, market, rest, reward, chest (the five `gc_draw_card` consumers).
   A bank-offset error shows as a wrong/garbled card, not a blank.
3. **Bank contents** — temporary debug: copy the first bytes of each
   seeded bank back to RAM and hex-dump them on screen; compare to the
   head of the corresponding `.bin`. (The hex-dump trick is already used
   in this project — see `CLAUDE.md`.)
4. **Performance** — the hand does not flicker or stutter on redraw. If it
   does, switch `gc_draw_card` to the hand-cache fallback.
5. **`.map` check** — after each phase, confirm `_CODE` shrank by the
   expected amount and the free margin before 0xA700 grew.
6. Bump `_game_version_string` and run `./code-server-compile.sh` after
   each significant step (per `CLAUDE.md`).

## Rollout

1. **`cards` → bank 0.** Loader module + reconnect + probe + seed of
   `CARDS.BIN`; `gc_draw_card` reads from the bank. Biggest single win
   (~9.4 KB), one access point. Verify end-to-end before continuing.
2. **`player` / `nodes` / `pipes` / `small_icons` / `enemies` → banks.**
   Same pattern per family; retire the `enemy_*_pack` ZX7B packs.
3. Confirm `_CODE` now fits below 0x4000. Code overlays (Fase 4 of
   `2026-09-10-loader-spike-findings.md`'s parent plan) become available —
   separate effort, not in this spec.
