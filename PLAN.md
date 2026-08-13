# PLAN — OSKernel 2026 Final

Updated 2026-08-13 (C13 active: post-CAgent corruption investigation; Round-3
DMA span fix verified).  Read `AGENTS.md`, this file, and the packet routed
below only; other history is routed by `review_packets/README.md`.

## C11 OJ verdict (2026-08-12, user-reported)

C11 (`c3c8c4da`, kernel tree `767ad4ce`, production RV `5528790d9de9…` / LA
`e30044996f1c…`, feature-off, 256 MiB heap) was **ACCEPTED, score 40**.
Raw outputs: `Riscv输出 (5).txt` (sha256 `4fdbeeab…`) and
`LoongArch输出 (5).txt` (sha256 `76ab717a…`); preservation copies under
`2026OSImage-Pub/.local/oj/c11-20260812/`.  Both outputs show the OJ shape
(RV `-m 16G -smp 8`, LA `-m 36G -smp 12`, no `-snapshot`), the sole group
`buildstorm-glibc` starting, `TOOLCHAIN_RESULT OK` + `MINIBUILD_RESULT OK`
on BOTH arches, then `BUILDSTORM_BEGIN mode=multi` and:

- RV: `executor.rs:293` `Option::unwrap()` on None panic at group time 363 s
  (the KNOWN executor-slot class) -> `!TEST FINISH!`.
- LA: repeated `[SIGSEGV] task=247 …/rustc pc=0x200ab7e20`
  fault_addr=0x220156168` (fixed PC; `resolver_for_lowering_raw` /
  hashbrown `RawTable::reserve_rehash` on `BindingKey NameResolution`);
  rustc resumed and re-faulted without termination.

`testcase cagent` count = 0 on both -> **CAgent NOT REACHED** (the 40 pts
are the toolchain/minibuild baseline, not a CAgent score).  Root cause of
CAgent NOT REACHED: `cagent_testcode.sh` exists in the OJ image but
`GROUP_ORDER` had no `cagent` entry, so it sorted AFTER buildstorm, which
never completes.  Full classification: C12 packet.

## Current task: C13 — post-CAgent state corruption (Option B)

Packet: `review_packets/2026-08-12-c13-post-cagent-corruption/`.  Decision:
investigate and fix the post-CAgent corruption BEFORE any C12 submission;
A/C would carry reproduced regressions into a candidate and risk the C11
40-pt baseline.  C12 CAgent-first change stays as the experiment base, NOT
a candidate until regressions recover.  Baseline frozen (branch
`dev/post-c11-20260811` @ `5dcf2bb`, C11/main `c3c8c4da` untouched; C12
kernels RV `ed947114…` / LA `45b5dea6…`; container manifest/config, QEMU
9.2.1, pristine + injected image hashes — all in the packet).  No image
deletion, no untracked-file handling, no `git add -A`.

Recorded RED classes (C12 kernel, cagent-first order): storage-contract
post-cagent dual-arch zero-fill (`…085429Z`/`…090030Z` — full-length reads,
GARBAGE in zero regions; same test BEFORE cagent ALL-GREEN); focused RV
9/12 (`…081918Z`): siginfo buddy `clear_used` panic (2^53-2), wait4-chain
`executor.rs:328` unwrap, dma-bounce `first_bad=3592` + cross-page FAIL;
LA 6/6 GREEN.

### C13 Gate 1 result (2026-08-12)

Three-variant RV repro: `zero_hole` RED in EVERY variant -> baseline ramfs
behavior (I/O never reaches lwext4; `/tmp` is RAMFS); teardown-only fix
rejected.

### C13 Gate 2 result (2026-08-12)

- **Fix 1 (ramfs zero-fill)**: `RamFile::writeat`/`truncate` extension pages
  now `frame.clear()`; root cause: reused frames carry junk (QEMU boots
  zeroed so early runs looked GREEN).  Verified: zero-fill 3 variants GREEN;
  storage-contract RV 2/2 + LA 2/2 ALL-GREEN.
- **Fix 2 -> narrow teardown fix** (two-phase split tried, then REVERTED
  per user decision 2026-08-12: it suppressed the buddy panic but the wedge
  fired 2/2+1/1 at the focused shape).  Final form: `kill_all_tasks` skips
  `exit()` on tasks holding the execution token (mid-poll; `exit` runs while
  the token is held) — same root cause (never free a mid-poll task's frames)
  with no exit-path semantics change.  Verified: siginfo-rv 2/2 GREEN (buddy
  panic GONE), wait4-chain-rv GREEN, cagent completes cleanly 4/4 (no wedge,
  no panic).  Working tree = C12 cagent-first + ramfs fix + narrow guard +
  cfg-gated diag probes; two-phase reverted to HEAD exactly.
- **dma-bounce-rv -> C13 Round-3 CLOSED (2026-08-13)**: root cause
  RE-ROOTED to kvirtio `dma_safe_slice` (kernel/driver/kvirtio/src/
  virtio_blk.rs) — the OLD predicate treated `len <= PAGE_SIZE` as a single
  page WITHOUT the start-page offset: a 4096-byte slice at offset 504 spans
  TWO pages, and a single virtio descriptor wrote the last 512 bytes from
  the adjacent physical frame (4096-504 = **3592 = the exact first_bad
  byte**; [C11V] SPAN-MISCLASSIFIED len=4096 start_off=504 spanned_pages=2,
  predicate=ACCEPT precise=REJECT).  The lwext4 cache-writeback attribution
  is WITHDRAWN; lwext4/write/pwrite/writev untouched.  Fix: `dma_safe_slice`
  walks every page boundary the byte range ACTUALLY spans (start translate +
  `phys(boundary) == start_phys + (boundary - ptr)`; overflow/缺页 => bounce).
  RED evidence: `focused-dma-r3diag` (old predicate + new checker)
  first_bad=3592 + 97 READBACK-MISMATCH; GREEN: `focused-dma-r3fixed`
  DMAWS OK + zero mismatches; production dma-bounce RV 2/2 + LA 2/2 GREEN
  (`focused-dma-r3fix-rv1/rv2/la1/la2`), post-CAgent storage-contract RV 2/2
  + LA 2/2 ALL-GREEN (cagent 10/10), focused matrix 12/12 GREEN (wait4-chain
  -rv/wait4-concurrent-rv matrix RED = known cagent-sh wedge, clean re-runs
  GREEN).  SIGILL RV 8/8 clean on the fix kernel (re-run slots because the
  known `executor.rs:328` unwrap — tracked OPEN, out of C13 scope — fired
  4/10; LA 8x running).  C11 archive corruption stays OPEN, NOT closed by
  this fix.  Full evidence: C13 packet + this PLAN.
- SIGILL: RV 8/8 + LA 8/8 GREEN on the fix kernel (LA one pass; RV re-run
  slots because the known `executor.rs:328` unwrap fired 4/10 — tracked
  OPEN, out of C13 scope).
- OJ-shape CAgent-first: RV 3x GREEN + LA 2x GREEN (`ojshape-r3fix-*`;
  validator all-green, cagent 10/10, toolchain/minibuild OK, zero panic).
  One RV slot (`-rv-3`) was RED with the known residual buddy
  `clear_used` panic at the buildstorm start (narrow-guard class,
  unrelated to the DMA fix) and was replaced GREEN (`-rv-4`).
- Wiki synced (executor.md, tasks-process.md, kvirtio.md, ext4fs.md).
  Next: precise diff + performance/timing comparison + three path-staged
  checkpoint plan, then await commit authorization.
Acceptance: minimal zero-fill RV 3x + LA 2x GREEN with control GREEN;
full post-CAgent storage-contract RV/LA 2x ALL-GREEN; siginfo /
wait4-chain / dma-bounce 2x GREEN + focused 12/12; SIGILL RV/LA 8/8;
feature-off CAgent-first OJ-shape RV 3x / LA 2x validator all-green with
CAgent 10/10 + toolchain/minibuild OK + zero panic/EXEC-SLOT; offline
`make -B all` real ELFs with diag markers scan-clean; make wiki-check + 26
wiki unit tests + C12/C13 validator negative tests + `git diff --check`;
then precise diff + three path-staged checkpoints await separate commit
authorization; push / main / OJ re-authorization required.  NOT required
this round: BuildStorm compile, C11 archive corruption, LA rustc SIGSEGV.

## C12 status (experiment base; BLOCKED as candidate)

C12 = verified RV fix1 (`IllegalInstruction(stval)` ->
`IllegalInstruction(sepc)`, commit `8568e35`) + CAgent-first ordering only
(`initproc.rs` GROUP_ORDER `"cagent"` between `ltp` and `buildstorm`, group
budget 600 s / task budget 90 s).  Packet:
`review_packets/2026-08-12-c12-cagent-first/`.  CAgent-first PROVEN dual-arch
(10/10 before BuildStorm in 12+ OJ-shape runs; toolchain/minibuild OK; zero
panics in the timed-build window).  Recorded non-CAgent RED classes: cagent-sh
exit wedge (`…055322Z`, byte-identical to the C13 dma-bounce starvation),
mount-syscall wedge, agent_lite exec 0/10, executor.rs:328 unwrap at the
cagent->buildstorm transition (`…073116Z`, OJ shape — post-C11 "executor
CLOSED" claim RE-OPENED; not seen in the C13 two-phase matrix), and the
post-cagent corruption (C13).  Verdict: goal PROVEN, but closure BLOCKED
pending C13; no checkpoints pushed, no OJ submission.

OJ-shape diagnostic runner/validator (RV 16 G/8 vCPU, LA 36 G/12 vCPU,
QEMU 9.2.1, 3,000 s platform cap, fresh copies of the pinned official
images written directly; official images/scripts untouched).  Local image
markers are PROVEN not fully identical to the OJ image, so results are
**OJ-shape diagnostic**, never OJ-equivalent official evidence.

## Gate dashboard

- Active candidate: C11 OJ trial `c3c8c4da` — ACCEPTED/40.  Default heap 256
  MiB (build.rs `0x1000_0000`; .bss 264.8 MiB both arches).  Probes removed:
  alloc-fail, panic-stack, LAST_SYSNO, heap heartbeat, nchunks, watchdog
  heap diag, temp allocator API, lwext4 malloc-fail probe (vendor checksum
  refreshed `460efd149f67`); stallprobe feature-off.  4 memory fixes kept
  (C10c buddy, IRQ-safe heap, segmented MemSet + spine + chunk fallback,
  MemArea 64 B, quarantine reservation, freeram fix, O_APPEND fix).
  Phase-2 gate CLOSED (2026-08-09): allocator 18/18; bare `make -B all` ->
  real ELFs; assets complete (`b5ec6ef8` clone + 11/11 hash verification).
- Storage contract: dual-arch ALL-GREEN 1x each (C11 pair, test BEFORE
  cagent); C13 = post-cagent RED as recorded above.  LA pre-existing:
  copyfilerange-musl + splice-musl FAIL (splice ENOSYS + copy_file_range
  content mismatch, byte-identical on frozen and fix1 kernels) — tracked
  LA1/LA2, not this round.
- BuildStorm official: still 0/3 COMPILE; C11 OJ run is the definitive
  local-shape evidence (see C11 verdict).  EXT4_GLOBAL retained
  (kernel/filesystem/ext4fs/src/lib.rs:34) without the "fixed corruption"
  attribution; libcore rlib archive corruption root cause OPEN (C11 packet);
  parked-thread wait fix REVERTED (buddy panic), parked leak = tracked todo;
  cargo 1970-clock "out of range integral type conversion" warning =
  artifact.  Official runs wait for load1 < 10; focused cases run meanwhile
  (420 s caps).
- Post-C11 executor-slot investigation CLOSED (2026-08-11, packet
  `2026-08-11-post-c11-executor-slot/`): empty-slot panic never fired in 8
  feature-off runs per arch; deterministic first diagnostic was the fix1
  SIGILL-misroute (stval vs sepc); post-fix1 short-core crossed the old
  boundary with zero same-class panics; attempt 2 re-exposed the C11 libcore
  corruption (LLVM sh_entsize 0xFFFF_FFFF_FFFF_F000) — root cause OPEN, out
  of post-C11 scope.  C13 `…073116Z` unwrap is the same executor class at
  the OJ shape — remains OPEN, out of C13 scope unless it fires inside a
  C13 repro.
- C8/C9 (CLOSED 2026-08-07): C8 exec zero-SIGSEGV (pcb sigaction reuse) —
  `2026-08-06-c8-rustar-first-fault/`; C9 user/kernel fault split + fixup —
  `2026-08-07-c9-kernel-fault/` (ax-io freeze reclassified to C10 liveness).
- C10 executor liveness: C10a/10b pcb Mutex + BTreeMap split_off; C10c
  allocator (O(1) dealloc, used-bitmap pyramid, TrackerMap, segmented
  MemSet, MemArea 64 B, O_APPEND) unit 18/18; run37zf FULL GREEN at 256 MiB
  — CLOSED 2026-08-09; packet `2026-08-07-c10-executor-liveness/`.
- Focused contract regression: 12/12 GREEN on the OJ-REJECTED C10 pair and
  again on fix1 feature-off pair (`focused-matrix-fix1-off-20260811T1800Z`,
  failures=0, zero panics).  Sigill RV/LA 8/8 each.  Run36/37 series:
  run37zf FULL GREEN (`3bfb9b2f…`); 64 MiB margin DROPPED; trace-free probe
  scan clean (2026-08-09).
- OJ submissions: C10 `ef0eb930…`/`b979c64c…` REJECTED (libcore rlib
  `st_name` archive error recurs); C11 `c3c8c4da` ACCEPTED/40.  No automatic
  resubmit; every submit needs explicit authorization.

## Execution boundary

- Sirgroup is the sole source-edit/Git/build endpoint (external gitdir
  `/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git`); old
  Mutagen sessions retired; One Way Safe sirgroup->Mac backup only; mypc /
  cslab read-only archives.  Checkpoint on `dev/*`; `main` = judged
  candidates.  Trusted builds/QEMU only from the canonical sirgroup dir with
  the pinned offline contest container (manifest `8d501be5…`, config
  `60e9bfa0…`), QEMU 9.2.1, official images, and the exact 3,000-second
  official limit; QEMU 9.2.1 is the submission reference.  Do not change
  official tests/images/markers/clocks/CPU counts.  No unapproved push, OJ
  retry, destructive cleanup, or performance trade against correctness.

## Retained accepted baseline

C188 writeback offset; C192 LA FPU retry; C198 no cross-thread force-unlock;
C224 O_TRUNC/allocator/hlt/validator; C225 atomic same-mount EXT4 rename;
C239 contiguous virtio DMA bounce; C240 default user SIGILL terminates;
C242 32-bit FUTEX_WAIT recheck; C248 direct-map `virt_to_phys` + exited-task
completion; C5 sys_ppoll/poll sigmask; C6 `tlb_epoch_bump` local-hart flush
(LA1 stale-TLB chain); C7 SA_SIGINFO a1 + rt_sigframe + mask semantics.

## Layer B correctness closure

LA kernel-window refill; cross-hart stale-TLB epoch; COW local TLB flush;
frame quarantine; virtio read bounce; clone child-before-yield; sbrk Mmap
type; exec sibling-thread exit; ext4 dir open real inode; default SIGSEGV
immediate exit.  Evidence: `...70-tracefree-preaccept-20260804/README.md`.

## Completion definition

Pre-board completion requires trace-free BuildStorm LA1+LA2+RV within the
official limit, CAgent RV+LA 10/10, preliminary compatibility, clean-export
reproducibility, and board runbooks.  QEMU success is not physical
acceptance.  Fixed official inputs: source `b5ec6ef8497e…` tree
`48bf203392ef…`, assets `2026OSImage-Pub/.local/official-assets/b5ec6ef8`,
platform limit 3,000 s, historical baselines RV 1616.09 s / LA 1985.21 s.
