# PLAN — OSKernel 2026 Final

Updated 2026-08-16 (C14b sort_rebuild-scramble fix: RED/GREEN dual-arch +
matrix 12/12 + storage-contract ALL-GREEN + SIGILL 8/8 + byte-identical +
wiki 26/26; OJ-shape ONE-SHOTs pending host load < 10; Gate 2 = combined
checkpoint commit awaiting authorization).  Read `AGENTS.md`, this file,
and the packet routed below only; other history is routed by
`review_packets/README.md`.

## C11 OJ verdict (2026-08-12, user-reported)

C11 (`c3c8c4da`, kernel tree `767ad4ce`, production RV `5528790d9de9…` /
LA `e30044996f1c…`, feature-off, 256 MiB heap) was **ACCEPTED, score 40**
(toolchain/minibuild baseline only).  Raw outputs under
`2026OSImage-Pub/.local/oj/c11-20260812/` (sha256 `4fdbeeab…` /
`76ab717a…`).  OJ shape: RV `-m 16G -smp 8`, LA `-m 36G -smp 12`, no
`-snapshot`.  RV: `executor.rs:293` unwrap at 363 s -> `!TEST FINISH!`.
LA: fixed-PC `[SIGSEGV]` storm (`RawTable::reserve_rehash` on
`BindingKey NameResolution`) without termination.  **CAgent NOT
REACHED** (`GROUP_ORDER` lacked `cagent`; it sorted after buildstorm,
which never completes).  Classification: C12.

## C13 — post-CAgent state corruption (CLOSED 2026-08-13)

Packet: `review_packets/2026-08-12-c13-post-cagent-corruption/`.  Three
fixes (ramfs zero-fill; narrow teardown guard; kvirtio `dma_safe_slice`
span walk) — gates all GREEN.  Residual OPEN (out of scope): executor.rs:328
unwrap, C11 libcore archive corruption.

## C14 — archive corruption first-boundary (CLOSED 2026-08-14)

Round-3 hit the archive boundary but the 3,000 s cap cut the read-back —
TIME-RED / attribution-insufficient; CLOSED per user directive.  Pivot to
deterministic BuildStorm/executor work.

## Pivot history: executor-slot + LA rustc SIGSEGV captures (2026-08-14)

RV executor-slot (`executor.rs:328` unwrap): 8+ capture attempts, ZERO
abnormal-slot fires — timing-sensitive race, diag infra stays armed.  LA
rustc storm: `[first-fault]` capture (`execslot-la-ojshape-…1205Z`)
established the stale-VMA root cause — fixed in the C14 section.

## Pivot task: MemSet::sub_area MAP_FIXED-overlap stale-VMA fix (C14, CLOSED)

Packet: `review_packets/2026-08-14-mmap-fixed-overlap/`.  Root cause of
the FIRST LA rustc storm: `sub_area`'s walk breaks at the first in-order
area and never visited an appended stale PROT_NONE MAP_FIXED VMA.  Fix:
`unsorted: bool` tail rule + `sub_area` entry `sort_rebuild`.  Gates
verified (RED→GREEN dual-arch, matrix 11/12, storage-contract ALL-GREEN,
wiki 26/26).  The C14b section below is this fix's own regression
(sort_rebuild's swap_remove merge) plus the closing-run storm.

## C14b — sort_rebuild swap_remove scramble (2026-08-15, IN PROGRESS)

Packet: `review_packets/2026-08-15-la-ojshape-sortrebuild-scramble/`.
The closing-run storm is NOT an allocator-state divergence: the fault-time
kernel VMA state was stale.  Root cause verified deterministically (verbatim
Python model of MemSet + syscall/mm over the real task=339 stream;
`harness/final-2026/model-memset-replay.py`, `analyze-mm-replay.py`): the
C14 fix's `sort_rebuild` k-way merge uses `swap_remove(0)` on the min-start
chunk head — the rebuilt list holds 5567-6224 inversions of ~5571-6228
areas while `unsorted=false`; `sub_area` walks break at an in-order area
and miss overlapping VMAs; the fault-path `partition_point` first-matches
the stale PROT_NONE VMA.  Fix applied (ONE file, memset.rs sort_rebuild:
pop-from-max-tail + reverse, O(1), order-preserving).  Fixed kernels
feature-off: RV `2ee3a8f3…` / LA `5e3c5cff…`.  Repro =
`sortrebuild-scramble-test.c` GENERATED from the closing-run serial
(task=339 L17500-L54079, 7240 ops replay table; write 0x223e04000).
**RED/GREEN dual-arch VERIFIED 2026-08-15**: RED (buggy `efeb9a98…` RV /
`2d148645…` LA) `storm-write FAIL rc=1 va=0x223e04000` with the
byte-identical `vma=[0x223e04000,0x223e0c000) PROT_NONE` first-fault;
GREEN (fixed) `SRSB status=OK failures=0` both arches.
Ladder (all GREEN on the feature-off fixed kernels, 2026-08-15/16):
focused matrix **12/12** (LA 6/6 + RV 6/6 after wedge retries —
`focused-matrix-srsbfix-…2140Z` LA side + `focused-matrix-srsbfix-rv2-…
0045Z` + retries `rv3-…0115Z`; the RV transition wedge fired ~50% of runs
at host load ~40, every retry GREEN — same kernel-independent class as
the C14 matrix 11/12); storage-contract dual-arch ALL-GREEN (RV retried
twice through the wedge); SIGILL RV 8/8 + LA 8/8.  NOTE: the first RV
pass + the first storage-RV + first SIGILL-RV runs used the execslotdiag
kernel by accident (`srsb-fixed-kernels-…/kernel-rv` copied after the diag
build overwrote the target; diag feature is behavior-invariant but NOT the
feature-off candidate) — all RV gates REDONE on feature-off `2ee3a8f3…`
and re-verified GREEN.  execslotdiag v2 capture (`execslot-capture-…
2200Z`): wait4-chain-rv GREEN, zero abnormal-slot fires (9th attempt) —
per the decision table no executor fix without an abnormal-slot capture.
Wedge-class analysis (2026-08-16): the cagent→buildstorm wedge has 3
pre-existing sub-classes — (a) stall (testcode never prints past the
group-start echo; watchdog still-running), (b) `executor.rs:328` unwrap
(C11/C12/C13-recorded), (c) buddy-allocator garbage-pointer dealloc panic
(`index out of bounds: len 1048576` — 7 prior occurrences in C10/C12/C13
logs, all RV, cagent-start window; the C11 libcore-corruption family,
root cause OPEN).  Wedge rate across rounds ~17-29%, unchanged by C14b.
Byte-identical rebuild (`build-srsb-byteidentical-…0040Z`): RV/LA match
the verified fixed kernels; wiki-check 26/26; `git diff --check` clean.
OJ-shape ONE-SHOTs (user decision 2026-08-16: no load-wait, immediate,
RV-first serial, load-contended diagnostic) — **BOTH DONE**:
- **RV** (`c14b-rv-ojshape-20260816T0510Z`, `2ee3a8f3…`, load ~54 tagged):
  TOOLCHAIN ok + MINIBUILD ok + **BUILDSTORM_BEGIN mode=multi (RV
  COMPILE started — FIRST EVER)**; zero panic/EXEC-SLOT/first-fault in the
  timed window (C11 OJ's 363-s executor panic did NOT recur); none of the
  three wedge classes; validator RED only on the known serial-interleaving
  testcase artifact (8/10).
- **LA** (`c14b-la-ojshape-close-20260816T0545Z`, `5e3c5cff…`, LA_GRACE
  2400, load ~57 tagged): **validator GREEN 11/11 (testcases 10/10,
  judge 10/10)**; **zero first-fault/SIGSEGV over the whole 42-min run —
  the closing-run storm point (~36-40 min) CROSSED cleanly**; COMPILE
  started (BUILDSTORM_BEGIN) but the build aborted at the first crate
  (compiler_builtins) on a rustc stdout-write assertion (user-space
  EPIPE-class output failure, image 5.9 GiB free — NOT ENOSPC, NOT a
  kernel memory issue; C11-adjacent open class).  No auto re-run.
Then Gate 2 (combined checkpoint 503cd7b + this fix).

## C12 status (experiment base; BLOCKED as candidate)

Packet: `review_packets/2026-08-12-c12-cagent-first/`.  Verified RV fix1
(`IllegalInstruction(stval)` -> `sepc`, commit `8568e35`) + CAgent-first
GROUP_ORDER (cagent between ltp and buildstorm; group 600 s / task 90 s
budgets).  CAgent-first PROVEN dual-arch (10/10 before BuildStorm in
12+ OJ-shape runs).  BLOCKED as candidate pending C13 closure (now
CLOSED); goal proven.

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
  cagent); C13 + this round = post-cagent ALL-GREEN both arches (bonus
  cagent 10/10 on both).  LA pre-existing: copyfilerange-musl +
  splice-musl FAIL (splice ENOSYS + copy_file_range content mismatch,
  byte-identical across kernels) — tracked LA1/LA2, not this round.
- BuildStorm official: still 0/3 COMPILE; C11 OJ run is the definitive
  local-shape evidence (see C11 verdict).  EXT4_GLOBAL retained
  (kernel/filesystem/ext4fs/src/lib.rs:34) without the "fixed corruption"
  attribution; libcore rlib archive corruption root cause OPEN (C11 packet);
  parked-thread wait fix REVERTED (buddy panic), parked leak = tracked todo;
  cargo 1970-clock "out of range integral type conversion" warning =
  artifact.  Official runs wait for load1 < 10; focused cases run meanwhile
  (420 s caps).
- Post-C11 executor-slot investigation CLOSED (2026-08-11, packet
  `2026-08-11-post-c11-executor-slot/`): empty-slot panic never fired in
  8 feature-off runs per arch; first diagnostic = fix1 SIGILL-misroute
  (stval vs sepc); attempt 2 re-exposed the C11 libcore corruption
  (LLVM sh_entsize 0xFFFF_FFFF_FFFF_F000) — root cause OPEN, out of
  scope.  C13 `…073116Z` unwrap = same executor class, remains OPEN.
- C8/C9/C10 (CLOSED): exec zero-SIGSEGV; fault split + fixup;
  allocator liveness (segmented MemSet, TrackerMap) — run37zf FULL
  GREEN at 256 MiB.
- Focused contract regression 12/12 GREEN (C10 pair + fix1 feature-off
  pair); SIGILL RV/LA 8/8 each; run36/37 series clean (2026-08-09).
- OJ submissions: C10 `ef0eb930…`/`b979c64c…` REJECTED (libcore rlib
  `st_name` archive error); C11 `c3c8c4da` ACCEPTED/40.  No automatic
  resubmit.  OJ-shape runs are diagnostic-class, never official
  acceptance.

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
