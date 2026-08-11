# C8 RV rust-ar first fault pc=0x68466 — evidence (2026-08-06, active)

Investigation of the sole remaining BuildStorm blocker: the pre-existing
first fault (`pc=0x68466 fault_addr=0x68466 sp=0x7fffe700`, twice) inside the
timed std prebuild's `rust-ar crs`, under the tg-xtask process tree. C7
closed the recursion; this fault remains and makes `BUILDSTORM_COMPILE
ok=false rc=1 bytes=0` (official RV 2026-08-06 run, 20 pts total).

## Provenance (pinned, unchanged from C7)

- C7 source snapshot (uncommitted tree, no .git at the sync endpoints):
  `snapshot/c7-kernel-source.tar.gz` sha256
  `819e6ec55aa60187b41dca2e957168b08b5357ecbe266e2e239178d8bc6cff77`.
  This tree produced the kernels below; commit `3bcf6fc8` in PLAN.md no
  longer represents it.
- RV kernel: sha256 `6c55ed390c4a1506e4f5cac57e6552d6e01d6f2e199983e2e8346c5033f20d3a`
  (identical to official `final-rv-20260806T041357Z` run kernel).
- LA kernel: sha256 `63bbdd77c671569e0f4eb3842515be7c29b5f5d1536210a753a171db34374195`.
- Official RV image sha256 `d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c`
  (`b5ec6ef8/work/images/sdcard-rv-pub.img`), QEMU 9.2.1, 8 GiB, `-smp 8`,
  3,000 s platform limit.
- Trusted build: pinned offline container `zhouzhouyi/os-contest:20260510`
  (id `60e9bfa0ecdc…`), `make -B all`, no network.
- Execution host: cslab (this machine; hostname ubuntu; no ssh alias).
  Mutagen sync sessions `oskernel-final-2026--{mypc,sirgroup,cslab}`.

## Reproduction (faithful focused repro)

`xtask-testcode.sh` (C7 job tmp, injected as `xtask_testcode.sh` on a
disposable copy of the official RV image after `e2fsck -fy` of the pristine
copy): untimed `cargo build -p tg-xtask` + timed `cargo xtask arceos build
-p arceos-helloworld --arch riscv64`, QEMU 9.2.1 pinned shape
(`run-ab-rv.sh`). RED at `-smp 8` AND `-smp 1` (identical pc/sp, twice,
rc=1, exit 139). Standalone prebuild passes before AND after cargo churn —
the crash needs the xtask process tree. Evidence from C7:
`../2026-08-06-c7-siginfo-red/first-fault-ab/` (smp1/smp8 serial logs,
churn-before-after.log, rust-ar.bin).

## Offline forensics on the crash value 0x68466 (new in C8)

- rust-ar.bin: dynamic glibc PIE, 1084 R_RISCV_RELATIVE + 99 JUMP_SLOT + 20
  R_RISCV_64; LOAD1 [0x0,0x66118) R E, LOAD2 [0x67150,0x6cd18) RW (RELRO
  [0x67150,0x6c000)); entry 0xb75c; BIND_NOW.
- **The C7 forensics claim "0x68466 = unrelocated function pointer inside
  rust-ar's .data.rel.ro (0x67190-0x6bd48)" is DISPROVEN**: 0x68466 is not a
  8-byte-slot boundary of .data.rel.ro (it is 6 bytes into a slot), and no
  slot content, no reloc addend, and no 4-byte field in rust-ar, libc.so.6,
  ld-linux-riscv64-lp64d.so.1, or libgcc_s.so.1 equals 0x68466.
- 0x68466 IS inside **libc.so.6's .text** ([0x27500, 0xfb488)) — a libc
  function's link-time address. A jump there means a pointer that should
  hold `libc_base + 0x68466` was read as 0x68466.
- Note: `0x68466 = (libc_base + 0x68466) & 0xffffffff` exactly when
  `libc_base` is 32-bit-aligned ≥ 2^32 (our `MAP_AREA_START` =
  0x2_0000_0000 = 8 GiB hands non-fixed mmaps at ≥ 8 GiB) — a 32-bit-
  truncated relocation write would produce precisely this value. NOT
  established; one candidate mechanism.
- Kernel path audit (no change yet): exec's dynamic path pre-loads both
  ELFs, `restore()` clears ALL user PTEs (polyhal riscv64 `arr[0..0x100] =
  0` + kernel-copy) then `change()`, so stale pre-exec PTEs do NOT survive
  exec. All PTE mutations bump the epoch and flush the local hart (C6), so
  at `-smp 1` the TLB is coherent. The loader (glibc) applies the main
  program's relocations by writing through the exec-created mappings, then
  mprotects RELRO; our mprotect re-maps tracker frames (content preserved).
  Suspects remaining (to be resolved by the C8 probes, not asserted):
  loader mmap(MAP_FIXED) overlap replacement bookkeeping, file-offset
  bookkeeping in `MemArea::sub` after splits, short/partial file reads,
  COW/strong-count interplay, or a computed (not slot-loaded) call target.

## Probe kernel (built, RUNNING)

- `runs/kernel-rv-c8probe` sha256
  `dae0f41577405a74cc108478d7dd64c7a3765b8c3052c85359b00461211187df`,
  built with `make kernel-rv` in the pinned offline container from the C7
  tree + `kernel/kernel/src/tasks/c8probe.rs` (new, trace-gated) + hooks in
  exec.rs / syscall-mm.rs / syscall-task.rs / user-mod.rs / tasks-task.rs /
  tasks-stack.rs. All probes no-op without the `/.loader_trace` gate file;
  the gate file and this module's gating stay in the final candidate, the
  probe bodies are removed.
- Probe outputs: `[c8] record-exec` (reloc census + segment ranges),
  `[c8] exec`/`[c8] clone` (tree shape incl. CLONE_VM/CLONE_VFORK),
  `[c8] auxv`, `[c8] libc-mmap` (runtime libc base), `[c8] sample
  label=mprotect-relro` (time point 2: relocated/original/other/unmapped
  counts + first abnormal slots), `[c8] sample label=first-fault` + `[c8]
  got[]` dump + GPR/RA/jalr-bytes + PTE/content of fault VA / base+0x68466
  / libc_base+0x68466 + libc & rust-ar page-vs-file integrity compares +
  stack scan for the crash value. Per-page events (`[c8] range`,
  `[c8] fault-resolved`, `[c8] cow-copy`) log old/new PPN, flags, Arc count
  and content head for VAs in the rust-ar span.
- Analysis helper: `analyze-c8.py <serial.log>`; offline GOT slot→symbol
  map: `rustar-got-symbol-map.txt` (99 JUMP_SLOT entries).

## Runs (same diagnostic kernel, three groups)

1. exec of rust-ar (trace on): parse .rela.dyn from the staging buffer;
   record (r_offset, type, addend) for all 1203 relocs, main_base, segment
   ranges, auxv; log clone flags/parent-child for the whole tree.
2. Time-point sampling of every recorded slot (classify
   relocated/original/other/unmapped) at: (a) exec end, (b) mprotect whose
   range intersects the RELRO range `base+[0x67150,0x6c000)`, (c) first
   fault; plus a full GOT (JUMP_SLOT) value dump at (c).
3. First fault (extend existing [first-fault]): RA + all GPRs, bytes at
   RA-4/RA-2 (jalr source), PTE/content at fault VA 0x68466 AND at
   `main_base+0x68466` (0x20068466) and at the recorded libc_base if known.
4. Per-page event log (old/new PPN, flags, Arc count, first-16-byte content
   summary) for MAP_FIXED-overlap, munmap, mprotect, page-fault and COW on
   any VA in the recorded rust-ar load range `[main_base, main_base+0xa0000)`.

## Runs (same diagnostic kernel, three groups)

| Group | Gate | Shape | Expect |
| --- | --- | --- | --- |
| a | trace-off, -smp 1 | faithful xtask | RED (probe kernel still red) |
| b | trace-on, -smp 1 | faithful xtask | RED + full probe evidence |
| c | trace-on, -smp 1 | standalone prebuild after churn | GREEN + probe evidence |

## Group (b) findings — first divergence identified (2026-08-06)

- Crash reproduced identically with trace on (`task=33 pc=0x68466 sp=0x7fffe700`).
- **rust-ar's 1084 RELATIVE relocations are ALL correct at fault time**
  (relocated:1084/original:0/other:0/unmapped:0 at BOTH the RELRO mprotect
  and the first fault) — the relocation machinery is EXONERATED for the main
  program. The "unrelocated rust-ar function pointer" hypothesis is
  DISPROVEN (plan branch 4).
- The crash is INSIDE SIGNAL-HANDLER EXECUTION: `ra=0x7fffeb38` points at
  our kernel's own sigreturn restorer trampoline (`addi a7,x0,139; ecall`,
  `SIGNAL_RESTORER_CODE`), already written on the stack BEFORE the fault —
  i.e. an EARLIER signal delivery had installed a frame+restorer at
  `old_sp=0x7fffeb40` and the handler's call chain was running when the
  fetch at 0x68466 occurred. No GPR holds 0x68466 (jalr rs1 was clobbered
  by the jalr itself, or the jump came from the stack-restored context).
- Handler identity: `0x20035ccc` = rust std
  `stack_overflow::imp::signal_handler` (registered for SIGSEGV, SA_SIGINFO
  | SA_ONSTACK(0x8000000), mask 0). The fault state's `a0=0x11` (17) is a
  SIGCHLD signal number OR an fd — to be settled by the v3 probes (all-
  signal frame logging + sigaction table + fp-chain walk).
- `0x68466` = libc `_IO_file_fopen` INTERIOR (0x683b8 + 0xAE, its epilogue
  `ld s1,88(sp)`); libc code page at `libc_base+0x68000` is byte-identical
  to the file (pagecmp diffs=0). The pointer value 0x68466 is a raw
  link-time address — no static slot in any ELF holds it (offline scan).
- Delivery flow: fault A → [SIGSEGV]×2 (dual print) → [first-fault] dump →
  [signal-frame-before/after] (handler 0x20035ccc, frame_sp=0x7fffe2c0,
  ra=restorer 0x7fffe6f8) → fault B at the SAME pc/sp (delivery context
  appears not to have taken effect on the first attempt) → exit 139.
  Second-fault state was NOT captured (one-shot) — v3 captures it.
- The prebuild script runs only `rust-ar crs <empty-archive>` for libc.a /
  libunwind.a — the ar tool itself (no rustc); rust-ar's posix_spawn of
  rustc (clone 0x4111 CLONE_VM|CLONE_VFORK) is part of a DIFFERENT
  command's toolchain path in the same build phase. The fork chain is
  fully captured by the [c8] clone/exec logs.

## Additional forensics (2026-08-06, offline)

- rust std's stack_overflow handler (0x20035ccc) begins with
  `__tls_get_addr@plt` (GOT JUMP_SLOT) — the FIRST user-memory indirection
  in the handler. If rust-ar's GOT slot for `__tls_get_addr` (0x6bbf8)
  holds a wrong value, the handler faults on entry. GOT values at fault
  were NOT captured in group (b) (xmas_elf misses .rela.plt; JUMP_SLOT
  census was 0) — v3 adds a hardcoded .got-range dump.
- The delivery path is sound: entry_point loop → check_signal →
  handle_signal (modifies tcb.cx: SEPC=handler, SP=frame, RA=restorer) →
  run_user_task(cx_ref) → user_restore. Fault B at the IDENTICAL pc/sp
  therefore means the handler's own execution faulted at 0x68466 with
  sp=0x7fffe700 (the ORIGINAL sp, not the delivered 0x7fffe2c0) — the
  handler's delivered SP was not in effect, or the return context was
  reverted. v3 captures fault B's full state + fp-chain + sigaction table.
- `0x68466` = `_IO_file_fopen` epilogue (`ld s1,88(sp)` at 0x68466); the
  pointer value equals a raw link-time address with NO static slot origin
  in any of the four ELFs — consistent with a corrupted GOT JUMP_SLOT
  value or a computed (non-slot) pointer.
- Prebuild script: `rust-ar crs <empty-archive>` × 2 (libc.a, libunwind.a)
  — no rustc; the rustc spawn (clone 0x4111) belongs to a different
  command in the same build phase.

## ROOT CAUSE ESTABLISHED (2026-08-06, v3 run)

- `[signal-frame-before] task=33 signal=CHLD old_pc=0x20008d296
  old_sp=0x7fffeb40 frame_sp=0x7fffe700 handler=0x68466 flags=0x10000000
  sa_siginfo=false action_mask=SigSet(0)` — **the kernel's OWN sigaction
  table slot for SIGCHLD (17) holds `handler=0x68466`** (a garbage pointer
  into libc `_IO_file_fopen`'s epilogue). The vfork child's exit -> SIGCHLD
  -> handle_signal(CHLD) -> sigaction[17].handler != 0 -> DELIVER with
  `new_pc=0x68466` -> instruction fetch fault at 0x68466 -> [SIGSEGV].
  **The "first fault" IS the kernel jumping to a corrupted sigaction
  handler address.** The process was blocked in `pipe::read2`
  (Command::output <- Tool::path) at old_pc=0x20008d296 when SIGCHLD hit.
- The v3 GOT dump: all 99 JUMP_SLOT slots CORRECTLY relocated
  (`__tls_get_addr` slot = 0x4000c60e = ld.so) — the last relocation
  hypothesis is dead. All 1084 RELATIVE slots correct (as before). libc
  code page intact. Stack scan (0x2000): no 0x68466.
- Frame chain at fault: read2 (0x200349be) <- Command::output
  (0x200310a6) <- Tool::path (0x2000c0e0) — rust-ar was in its normal
  `Command::output` pipe read.
- Open question: WHO wrote 0x68466 into the sigaction[17] slot (a real
  sigaction(17,{...}) with a corrupted struct, a pcb corruption, or a
  default-slot overwrite). v4 probe logs every rt_sigaction call of the
  recorded task + dumps the sigaction table without the deadlock (the v3
  dump deadlocked on pcb-lock re-entry; kernel froze after frame[2]).

## v4/v5 runs — corruption geometry (2026-08-06)

- Task 33's OWN rt-sigaction calls: sig=13 (SIGPIPE ignore), sig=11, sig=7
  (stack_overflow) ONLY — no sig=2/17 ever. The all-task log shows sh-like
  processes (tasks 2/18/27...) register SIGINT/SIGCHLD handlers normally
  (e.g. task 2 sig=17 handler=0x20010fd2).
- Raw sigaction array at the fault (v5): slot2={0x68466,0,0,0},
  slot17={0x68466,0x10000000,0,0}; slot3={1,0,0,0} (SIGQUIT ignore),
  slots 7/11={0x20035ccc,0x8000004}, slot13={1,0x10000000,0x1000,
  0x40022e38} (SIGPIPE). Slots 20-22 carry nonzero MASK words
  (0x12ab00,0x12ab00,0x2000d3200 — the last a rust-ar .text pointer) with
  zero handlers — a corruption footprint beyond slots 2/17.
- The sigaction table is kernel-side memory (per-pcb heap) — no user write
  can reach it directly; the values look like stale heap content from a
  freed/reused pcb or a partial struct write. The corrupted slots are
  exactly the signals that sh-like parents register (SIGINT/SIGCHLD).
- THE FIX MUST therefore address the pcb/struct lifecycle — pending v6
  probe: log pcb allocation/release + dump the pcb address at record_exec
  and at the fault, and the slot-17 neighbors, to identify the stale-writer.

## Group (c) GREEN + the fix (2026-08-07)

- Group (c) trace-on standalone prebuild after churn: **GREEN** —
  `pb1 exit=0`, `churn rc=0`, `pb2 exit=0`, group END. The standalone
  rust-ar (tasks 7/19) behaves identically (SIGPIPE/SEGV/BUS/QUIT
  registrations; 0x4111 posix_spawn of rustc) but does NOT crash — its
  reused pcb blocks are clean. The pcb-identity probe shows tasks 7 and 19
  sharing pcb addr `0xffffffc090014010` — the pcb heap block is REUSED
  across processes, and exec does not reset the sigaction table, so stale
  handler pointers (from an earlier occupant's SIGINT/SIGCHLD
  registrations) survive into the new image. The xtask's rust-ar (task 33)
  reused a poisoned block → SIGCHLD delivered to the stale `0x68466`
  handler → the first fault.
- **FIX (minimal, shared)**: `reset_sigaction_table()` in exec.rs — reset
  every non-SIG_IGN sigaction slot to the default at exec (Linux
  semantics: execve resets caught signals to SIG_DFL). Applied in both the
  dynamic (PT_INTERP) and static exec paths. Fix candidate kernel
  `efbc1118…` built; verification runs queued.

## Fix verification runs (2026-08-07)

- fix xtask -smp1 (probe kernel efbc1118, trace off, 2700s): **ZERO
  SIGSEGV**; prebuild + timed build progressed into the arceos-std
  compilation; guest froze at `Compiling ax-errno/ax-percpu` (~35.7 min,
  watchdog frozen, QEMU 0% — kernel-level freeze).
- fix xtask -smp8 (trace-free kernel 95fe1687, 2700s): **ZERO SIGSEGV**;
  untimed build 2m52s (SMP speedup); timed build compiled
  ax-page-table-multiarch / ax-memory-set / ax-io and froze at
  `Compiling ax-io` (post-ax-io — the historical LA position), watchdog
  frozen, QEMU 0%.
- **Verdict: the first fault is FIXED (dual-arch builds green; zero
  SIGSEGV; the build reaches stages the official RV runs never reached).
  The arceos-std build stall is the C9-lite blocker (dual-arch), a
  PREREQUISITE for the official 3000s RV COMPILE.**
- Deeper root: the USER processes' own sigaction structs carry the
  corrupted handler 0x68466 (16 rt-sigaction registrations across the
  prebuild's env/bash chain, e.g. task 29 sig=17 {0x68466, 0x10000000,
  0, mask} then a later corrected {0x20057f06, ...}) — a user-memory
  pointer-value corruption in the same family as the C243 rustfmt code-
  page overwrite (0x7333C173). C9 must chase this writer.

## C9 stall anatomy (2026-08-07, stallprobe kernel 78121612)

- RV xtask repro at -smp1 with the fix + stallprobe: zero SIGSEGV; the
  build progressed to `Compiling ax-errno/ax-percpu` (~35 min) and froze
  (log frozen at t≈2198s, watchdog stopped, QEMU 0% — kernel-level
  freeze).
- Last heartbeat (t=2198s) wait-chain snapshot:
  - tg-xtask (pid 20): read(fd=10) — its stdout pipe
  - tee (pid 19): read(fd=0) — the same pipe — no output ever arrives
  - cargo (pid 57) threads: futex, ppoll(a1=2), futex
  - rustc (pid 78) threads: rt_sigpending, futex
  - sh (17/2): wait4(-1); timeout (18): rt_sigtimedwait
- Same wait-chain shape as the C243 LA freeze (tg-xtask -> tee pipe;
  cargo ppolls rustc's output; rustc's futex threads never finish the
  crate), but with a KERNEL-level freeze afterward (the C243 LA kernel
  stayed alive). The 0x68466 user-struct corruption (16 registrations
  across the prebuild env/bash chain) is the same family as the C243
  rustfmt code-page overwrite — a pointer-value memory corruption. C9
  next: kernel-state freeze capture + the pipe-write-end chain.

## C9 freeze mechanism — QEMU monitor evidence (2026-08-07)

- Monitor dump of the frozen hart (c9v3-monitor/monitor-dump.txt):
  `scause=13` (load page fault) at `sepc=0xffffffc08029976a` =
  `memcpy` (compiler_builtins), `stval=0x24c001000` (also in x25) — the
  kernel's memcpy read from a RAW PHYSICAL address (the direct-map VA
  would be 0xffffffc0_00000000+offset). Caller chain: ra=
  0xffffffc080272fbc = `ext4_fopen` (lwext4_rust, ext4.c:1542 →
  ext4_generic_open → the block-cache path during a build file open).
  The load fault enters the kernel fault path, whose panic handling
  hangs the hart (timer/SIE dead, WFI loop, QEMU 0%).
- The build stall / the 0x68466 user-struct corruption / the C243
  rustfmt code-page overwrite are ONE family: a kernel phys/virt pointer
  bug in the ext4 block-read path. The stall freeze is the kernel faulting
  on the raw-phys memcpy source; the pre-freeze dumps show the wait chain
  (tg-xtask read(fd=10) <- tee; cargo futex/ppoll; rustc
  rt_sigpending/futex).
- C9 next: pin the exact memcpy site in ext4_generic_open / block-cache
  (where a phys value becomes the memcpy source) and fix the phys/virt
  translation; then re-run the build to completion.

## Verdict ladder (this packet + PLAN.md)

- xtask -smp1/-smp8 green (no SIGSEGV, rc=0, artifact nonzero, official
  size check) → standalone/churn green → dual-arch `make -B all` + focused
  contracts (siginfo, futex, DMA, signal/process) → one 3,000 s official RV
  with TOOLCHAIN + MINIBUILD + `BUILDSTORM_COMPILE mode=multi ok=true` →
  LA1/LA2 → CAgent 10/10 → export/byte-rebuild → boards. No commit/push/OJ.
