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

.module mem_system

.include "sys/mem.h.s"
.include "globals.inc"

;;
;; Start of _DATA area
;;
.area _DATA

sys_mem_is_128k::   .db 0       ;; 1 = 128K available, 0 = 64K only
_smem_test_save:    .db 0       ;; saves the original value of the test byte
                                 ;; (this one has no placement constraint —
                                 ;; only _smem_test_byte below does, see it)

;; SHOULD be fixed inside &4000-&7FFF (the banking window) -- the
;; detection only works because writing here while a bank is in lands in
;; the EXTRA bank, not in normal RAM. It was a separate ".area _ABS_MEMTEST
;; (ABS)" + ".org 0x7FF0" (same pattern as main.s's transparency_table),
;; but (a) that address collides with the live _DATA area at the current
;; code size anyway (see cfg/build_config.mk's note -- pinning it there
;; corrupted a real variable, tried and reverted 2026-08-21) and (b) an
;; unpinned ABS area like this competes with the transparency_table for
;; the linker's natural address-0 slot, which MUST go to the table (its
;; content needs to actually be written into the binary -- see build_
;; config.mk's -Wl-b_MSG_BUF0 comment for why forcing an address doesn't
;; guarantee that). So: plain _DATA byte for now, wherever the linker
;; puts it -- bank detection stays a no-op (always reports 64K-only,
;; harmless) until the banking window has genuine free space and this can
;; be properly re-pinned.
_smem_test_byte:    .db 0

;; LANDMINE NOTE (loader-banking branch, V.217): as of this branch, plain
;; _DATA (this byte included) links INSIDE 0x4000-0x7FFF -- it moved there
;; once _CODE shrank from the sprite-to-bank migration. That's safe ONLY
;; because nothing here leaves a bank paged in while touching _DATA: every
;; sys_mem_copy_to/from_bank call pages in, copies, and pages back out
;; within one DI-protected stub call. Future code that pages a bank in and
;; leaves it in for an extended operation (sys_mem_bank_in/sys_mem_bank_out,
;; already documented as unsafe to call from inside the window) must not do
;; so while _DATA might be read or written, or normal-RAM variables will
;; silently read/write into whatever bank is paged in instead.

.area _DATA

;;------------------------------------------------------------------------------
;;
;;  Banking stub source bytes.
;;
;;  This 19-byte sequence is copied to SYS_MEM_STUB_ADDR (&0200) at init time.
;;  From there it can safely bank-in an extra RAM bank, run LDIR, and bank-out,
;;  even though the &4000–&7FFF window (where game code lives) is swapped out
;;  for the duration.
;;
;;  Calling convention (after copying to &0200):
;;    A  = banking configuration byte (SYS_MEM_BANK_CONFIG_BASE + bank)
;;    HL = source address
;;    DE = destination address
;;    BC = byte count
;;  Returns with normal banking restored. The RET is safe because banking is
;;  restored before the instruction executes, so the return address is always
;;  reachable even if the caller lives inside the window.
;;
;;  DI is NOT optional. int_handler1 lives in _CODE at &4000+, i.e. inside the
;;  window. An interrupt taken while the bank is in would vector through &0038
;;  into whatever the extra bank holds at the handler's address — a jump into
;;  garbage. The whole bank-in..bank-out span therefore runs under DI.
;;
;;  Stub disassembly:
;;    di                 ;  F3         — no interrupts while the window is swapped
;;    push bc            ;  C5         — save byte count (BC will be clobbered)
;;    ld bc, #&7F00      ;  01 00 7F   — banking port
;;    out (c), a         ;  ED 79      — switch to extra bank  ← window changes here
;;    pop bc             ;  C1         — restore byte count
;;    ldir               ;  ED B0      — copy BC bytes HL→DE  (reads from extra bank)
;;    ld a, #&C0         ;  3E C0      — SYS_MEM_BANK_NORMAL
;;    ld bc, #&7F00      ;  01 00 7F   — banking port
;;    out (c), a         ;  ED 79      — restore normal banking ← window restored here
;;    ei                 ;  FB
;;    ret                ;  C9         — safe: window is back to normal RAM
;;
;;  CRITICAL: the STACK must not live in &4000-&7FFF. The `push bc`/`pop bc`
;;  pair straddles the bank switch, so a stack inside the window would be
;;  swapped out between them and `pop bc` would read garbage from the extra
;;  bank. The current firmware stack is near &BFxx, outside the window.
;;
_sys_mem_stub_src::
    .db 0xF3                ;; di
    .db 0xC5                ;; push bc
    .db 0x01, 0x00, 0x7F   ;; ld bc, #SYS_MEM_BANKING_PORT (&7F00)
    .db 0xED, 0x79          ;; out (c), a   → extra bank mapped in
    .db 0xC1                ;; pop bc
    .db 0xED, 0xB0          ;; ldir
    .db 0x3E, 0xC0          ;; ld a, #SYS_MEM_BANK_NORMAL (&C0)
    .db 0x01, 0x00, 0x7F   ;; ld bc, #SYS_MEM_BANKING_PORT (&7F00)
    .db 0xED, 0x79          ;; out (c), a   → normal banking restored
    .db 0xFB                ;; ei
    .db 0xC9                ;; ret
_sys_mem_stub_end::         ;; _sys_mem_stub_end - _sys_mem_stub_src = 19 bytes

;;
;; Start of _CODE_BOOT area (see main.s's _CODE_BOOT comment). Not pinned;
;; sdld places it after _DATA. sys_mem_init/detect run before
;; cpct_setVideoMode_asm disables the lower ROM, so this whole file stays at
;; an always-RAM address (bank_in/out/copy_* too — they're also safe to
;; call later from below 0x4000, but keeping the whole file together is
;; simpler and their footprint is tiny).
;;
.area _CODE_BOOT

;;-----------------------------------------------------------------
;;
;; sys_mem_init
;;
;;  Compatibility initialization entry point. Installs the stub, detects the
;;  machine capacity and returns the same result as sys_mem_detect.
;;  Input:
;;  Output: A = 0 and Z = 1 for 64K; A = 1 and Z = 0 for 128K; carry clear
;;  Modified: AF, BC, DE, HL
;;
sys_mem_init::
    jp sys_mem_detect

;;-----------------------------------------------------------------
;;
;; sys_mem_detect
;;
;;  Step 1 — Install the banking stub:
;;    Copy _sys_mem_stub_src (19 bytes) to SYS_MEM_STUB_ADDR (&0200).
;;    This is a plain LDIR with no banking; always safe.
;;
;;  Step 2 — Detect 128K RAM:
;;    !!! CURRENTLY A NO-OP — always reports 64K. !!!
;;    The probe only works if _smem_test_byte lives INSIDE &4000-&7FFF (the
;;    banking window): the point is that a write to it while a bank is paged
;;    in lands in the EXTRA bank, not normal RAM. Today _smem_test_byte is a
;;    plain _DATA byte the linker parks at ~&817E, OUTSIDE the window, so the
;;    probe write always hits normal RAM and the result is always "64K".
;;    See the _smem_test_byte comment in the _DATA section above for why it
;;    is not pinned yet (the window has no free space — _CODE fills it).
;;    Re-pin it (own ABS area + -Wl-b to a free window address) once the
;;    banking-overlay work frees space in &4000-&7FFF.
;;
;;    Intended algorithm, for when it is re-pinned:
;;      Write &AA to _smem_test_byte (in-window).
;;      Write &55 to SYS_MEM_DET_PATTERN_ADDR (&0213) — outside the window.
;;      Preserve extra-bank-0's byte at the test address in
;;        SYS_MEM_DET_SAVE_ADDR (&0214), also outside the window.
;;      Call the stub to copy that &55 into _smem_test_byte via extra bank 0:
;;        · while the stub runs, &4000-&7FFF = extra bank 0;
;;        · DE (_smem_test_byte) in-window → write lands in the extra bank;
;;        · HL (&0213) out-of-window → reads normal RAM (&55). 
;;      Read back: still &AA → independent extra bank → 128K; &55 → 64K.
;;
;;  Safe to call repeatedly: both the normal-RAM byte and bank 0 byte used by
;;  the probe are restored before return.
;;  Input:
;;  Output: A = 0 and Z = 1 for 64K; A = 1 and Z = 0 for 128K;
;;          carry clear; sys_mem_is_128k receives the same boolean value
;;  Modified: AF, BC, DE, HL
;;
sys_mem_detect::
    ;; --- Step 1: copy stub to free low RAM at &0200 ---
    ld hl, #_sys_mem_stub_src
    ld de, #SYS_MEM_STUB_ADDR
    ld bc, #(_sys_mem_stub_end - _sys_mem_stub_src)
    ldir                            ;; plain copy, no banking

    ;; --- Step 2: detect 128K ---
    ;; Save the current value of the test byte so we can restore it
    ld a, (_smem_test_byte)
    ld (_smem_test_save), a

    ;; Preserve the byte at the same address in bank 0. On a 64K machine the
    ;; Gate Array mapping aliases normal RAM, which is also safe and restored.
    ld a, #SYS_MEM_BANK_CONFIG_BASE
    ld hl, #_smem_test_byte
    ld de, #SYS_MEM_DET_SAVE_ADDR
    ld bc, #1
    call SYS_MEM_STUB_ADDR

    ;; Write detection pattern &AA into normal RAM at the test byte
    ld a, #0xAA
    ld (_smem_test_byte), a

    ;; Write &55 just past the stub, outside the window so it survives the switch
    ld a, #0x55
    ld (SYS_MEM_DET_PATTERN_ADDR), a

    ;; Call the stub to copy that &55 byte to the test byte in extra bank 0.
    ld a, #SYS_MEM_BANK_CONFIG_BASE     ;; bank 0 (config 4 = &C4)
    ld hl, #SYS_MEM_DET_PATTERN_ADDR    ;; source: &55, outside the window (&0213)
    ld de, #_smem_test_byte             ;; dest:   inside the window → extra bank
    ld bc, #1
    call SYS_MEM_STUB_ADDR              ;; stub at &0200 — safe

    ;; Read the test address back from normal RAM (stub restored normal banking)
    ;; &AA → write went to the extra bank (independent) → 128K confirmed
    ;; &55 → write went to normal RAM (same physical memory) → 64K only
    ld a, (_smem_test_byte)
    cp #0xAA
    ld a, #SYS_MEM_CAPACITY_64K
    jr nz, _smi_no128k
    ld a, #SYS_MEM_CAPACITY_128K
_smi_no128k:
    ld (sys_mem_is_128k), a
    ld b, a                             ;; preserve result while restoring test byte

    ;; Restore the original test byte value
    ld a, (_smem_test_save)
    ld (_smem_test_byte), a

    ;; Restore the byte touched in bank 0. On a 64K machine this simply writes
    ;; the original normal-RAM byte back to the same physical location.
    push bc
    ld a, #SYS_MEM_BANK_CONFIG_BASE
    ld hl, #SYS_MEM_DET_SAVE_ADDR
    ld de, #_smem_test_byte
    ld bc, #1
    call SYS_MEM_STUB_ADDR
    pop bc
    ld a, b
    or a                                ;; publish Z according to capacity, clear carry
    ret

;;-----------------------------------------------------------------
;;
;; sys_mem_copy_from_bank
;;
;;  Copy BC bytes from extra RAM bank A into normal RAM at DE.
;;  Delegates entirely to the stub at SYS_MEM_STUB_ADDR (&0200) so it
;;  is safe to call from any address, including &4000–&7FFF.
;;
;;  Execution trace:
;;    1. This routine adds the bank offset to A and calls &0200.
;;    2. Stub runs from &0200 (free low RAM):
;;         banks in → HL reads from extra bank → LDIR fills DE → banks out → ret
;;    3. RET returns here (normal banking restored) → RET returns to caller.
;;
;;  CONSTRAINT: DE must not point into &4000–&7FFF. If it did, the write
;;  would land in the extra bank instead of normal RAM.
;;
;;  Input:  A  = extra bank (0–3)
;;          HL = source address in bank (&4000–&7FFF range)
;;          DE = destination in normal RAM (must not be &4000–&7FFF)
;;          BC = byte count
;;  Output: carry clear on success; carry set on 64K or invalid bank
;;  Modified: AF, BC, DE, HL
;;
sys_mem_copy_from_bank::
    cp #SYS_MEM_NUM_EXTRA_BANKS
    jr nc, _smem_copy_unavailable
    push af
    ld a, (sys_mem_is_128k)
    or a
    jr z, _smem_copy_unavailable_pop
    pop af
    add a, #SYS_MEM_BANK_CONFIG_BASE   ;; A = &C4..&C7
    call SYS_MEM_STUB_ADDR
    or a                               ;; success: carry clear
    ret

;;-----------------------------------------------------------------
;;
;; sys_mem_copy_to_bank
;;
;;  Copy BC bytes from normal RAM at HL into extra RAM bank A at DE.
;;  Delegates to the stub at &0200 — safe from any address.
;;
;;  CONSTRAINT: HL must not point into &4000–&7FFF. If it did, the read
;;  would come from the extra bank instead of normal RAM.
;;
;;  Input:  A  = extra bank (0–3)
;;          HL = source in normal RAM (must not be &4000–&7FFF)
;;          DE = destination address in bank (&4000–&7FFF range)
;;          BC = byte count
;;  Output: carry clear on success; carry set on 64K or invalid bank
;;  Modified: AF, BC, DE, HL
;;
sys_mem_copy_to_bank::
    cp #SYS_MEM_NUM_EXTRA_BANKS
    jr nc, _smem_copy_unavailable
    push af
    ld a, (sys_mem_is_128k)
    or a
    jr z, _smem_copy_unavailable_pop
    pop af
    add a, #SYS_MEM_BANK_CONFIG_BASE   ;; A = &C4..&C7
    call SYS_MEM_STUB_ADDR
    or a                               ;; success: carry clear
    ret

_smem_copy_unavailable_pop:
    pop af
_smem_copy_unavailable:
    scf
    ret

;;-----------------------------------------------------------------
;;
;; sys_mem_bank_in
;;
;;  Map extra bank A into &4000–&7FFF and return.
;;  !! ONLY SAFE when this routine is NOT in the &4000–&7FFF region. !!
;;  After the OUT instruction the window is swapped; the RET opcode
;;  that follows is now in the extra bank — if it contains garbage,
;;  execution will go haywire. This function is only reliable when
;;  called from code above &7FFF (e.g. a loader at &8000+).
;;
;;  Typical use: from a one-time loader living above &7FFF, bank in,
;;  bulk-write data directly to &4000–&7FFF, then call bank_out.
;;  For all in-game data transfers, prefer sys_mem_copy_to/from_bank.
;;
;;  Input:  A = extra bank (0–3)
;;  Output: -
;;  Modified: AF, BC
;;
sys_mem_bank_in::
    add a, #SYS_MEM_BANK_CONFIG_BASE
    ld bc, #SYS_MEM_BANKING_PORT
    out (c), a
    ret

;;-----------------------------------------------------------------
;;
;; sys_mem_bank_out
;;
;;  Restore normal banking (&4000–&7FFF = normal game RAM).
;;  !! Only safe when called from code NOT executing from the &4000–&7FFF
;;  window while it is swapped out. !!
;;
;;  Input:  -
;;  Output: -
;;  Modified: AF, BC
;;
sys_mem_bank_out::
    ld a, #SYS_MEM_BANK_NORMAL
    ld bc, #SYS_MEM_BANKING_PORT
    out (c), a
    ret
