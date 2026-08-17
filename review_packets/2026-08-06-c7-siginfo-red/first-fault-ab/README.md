# First fault pc=0x68466 — A/B and forensics (2026-08-06)

The C7 fix eliminated the SIGSEGV recursion; the pre-existing FIRST fault
remains and is now the sole BuildStorm blocker (`BUILDSTORM_COMPILE ok=false
rc=1`, prebuild script's `rust-ar crs` dies 139).

## Reproduction (faithful focused repro)

`xtask-testcode.sh` (job tmp): untimed `cargo build -p tg-xtask` + timed
`cargo xtask arceos build -p arceos-helloworld --arch riscv64` on the C7 RV
kernel, official image, pinned QEMU 9.2.1.

| Run | SMP | Result |
| --- | --- | --- |
| smp8-serial.log | 8 | CRASH `pc=0x68466 fault_addr=0x68466 sp=0x7fffe700` x2, rc=1, 139 |
| smp1-serial.log | 1 | CRASH identical pc/sp, rc=1, 139 |
| smp1-no-untimed.log | 1 | CRASH identical pc/sp (no explicit untimed build; cargo rebuilt tg-xtask during the timed phase) |
| churn-before-after.log | 1 | prebuild exit=0 BEFORE churn AND AFTER `cargo build -p tg-xtask` (no crash) — churn alone does not trigger it |

Standalone runs of the exact prebuild script (with or without cwd=/work/tgoskits,
with or without prior churn) all pass. The crash needs the prebuild spawned
from the tg-xtask process tree.

## Verdict on the prescribed fallback

**The first fault is NOT a cross-hart TLB issue**: it reproduces at `-smp 1`
identically (same pc, same sp, twice). The user's prescribed A/B is complete.

## Forensics

- Crash pc = fault_addr = 0x68466: an instruction fetch from an unmapped
  address — the process JUMPED there.
- rust-ar is a **dynamic glibc PIE** (interpreter /lib/ld-linux-riscv64-
  lp64d.so.1, 1084 R_RISCV_RELATIVE relocations, entry 0xb75c). 0x68466 is
  inside **.data.rel.ro** (0x67190-0x6b918) — the relocated read-only data
  (function-pointer/vtable tables). A jump to the link-time address 0x68466
  = a call through a **function pointer that still holds its link-time
  value** — the glibc loader's RELATIVE relocation write for that pointer
  was lost/misdirected in the xtask context.
- The kernel maps main ELF + ld.so and jumps to the loader (exec.rs dynamic
  path); the loader performs all relocations. Standalone execs relocate
  correctly; under the xtask tree the relocation writes miss.
- Audited all user PTE-mutation paths (map task.rs:312, unmap/mprotect
  memset.rs:156/190/216, COW resolve_cow_write -> map, demand-paging ->
  map): every one calls tlb_epoch_bump, and C6 flushes the local hart on
  bump — so at SMP=1 the TLB is coherent and the simple stale-TLB/missing-
  flush hypothesis does NOT hold. The mechanism is in the exec/loader
  interplay (auxv, page-table restore/change, loader MAP_FIXED remap, or
  COW under the loader's writes) — a NEW investigation (C8), out of C7
  scope.
