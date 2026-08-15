# PLAN — OSKernel 2026 Final

Updated 2026-08-15 (C14-pivot mmap-fixed-overlap fix: cumulative gates
done — matrix 11/12, storage-contract dual-arch ALL-GREEN, final build
byte-identical, wiki 26/26; LA OJ-shape closing run RED-diagnostic:
C11-class storm eliminated, new legit-denial handler-loop storm
recorded; Gate 2 = diff + commit message awaiting authorization).  Read
`AGENTS.md`, this file, and the packet routed below only; other history
is routed by `review_packets/README.md`.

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

Packet: `review_packets/2026-08-12-c13-post-cagent-corruption/`.
Three fixes on the C12 base: ramfs zero-fill; narrow teardown guard
(two-phase split tried then REVERTED); kvirtio `dma_safe_slice` walks
every spanned page boundary.  Gates: post-CAgent storage-contract
RV/LA 2/2 ALL-GREEN, focused matrix 12/12, SIGILL 8/8, OJ-shape
cagent-first validator all-green, zero cfg-gated diag markers.
Residual OPEN (out of scope): executor.rs:328 unwrap, C11 libcore
archive corruption.  Wiki synced; checkpoints await authorization.

## C14 — archive corruption first-boundary diagnosis (CLOSED 2026-08-14)

Round-3 reached the archive boundary (`SHADOW-BOUND`; first 8 KiB
read-back CLEAN) but the 3,000 s cap cut the read-back — TIME-RED /
attribution-insufficient; CLOSED per user directive (probes stay
cfg-gated; evidence `…/2026-08-13-c14-archive-boundary/round3-20260814/`).
Pivot: deterministic BuildStorm/executor work (below).

## Pivot history: executor-slot + LA rustc SIGSEGV captures (2026-08-14)

RV executor-slot (`executor.rs:328` unwrap, C11 OJ 363 s): 8+ capture
attempts with ZERO abnormal-slot fires — timing-sensitive race, diag
infra stays armed.  LA rustc storm: decisive `[first-fault]` capture
(`execslot-la-ojshape-…1205Z`, serial 52676-52684) established the
user-VM-address-space root cause (stale PROT_NONE MAP_FIXED VMA →
vma-permission-denied) — fixed in the next section.

## Pivot task: MemSet::sub_area MAP_FIXED-overlap stale-VMA fix (2026-08-14/15)

Packet: `review_packets/2026-08-14-mmap-fixed-overlap/`.  Plan approved
(Gate 1; ECC route orch-fix-defect, mask 0,2,4,5,6).  Root cause of the
LA rustc SIGSEGV storm verified end-to-end: `sub_area`'s walk breaks at
the first area with `start >= end`, which is correct only on a list
sorted by start — an appended stale PROT_NONE MAP_FIXED VMA (OJ serial
52676-52684) was never visited, and the fault-time first-match lookup
faulted `vma-permission-denied`.  Fix (ONE file, memset.rs +113/-1):
`unsorted: bool` + push tail rule (append below the list tail sets the
flag; C10 storm appends ascend → never fires) + `sub_area` entry
`sort_rebuild` (per-chunk sort + k-way merge into `alloc_chunk` chunks,
swap_remove moves, never empty) + `new`/`clear` reset; debug-only
sortedness assert.

- **RED verified dual-arch** (pre-fix kernels `a4e2e639…`/`616f7543…`):
  new deterministic repro `harness/final-2026/mmap-fixed-overlap-test.c`
  (5 subtests; subtest 1 = the L52679 shape with the breaker OUTSIDE the
  PROT_NONE range — the plan's original in-range blocker self-heals on
  the pre-fix kernel, corrected in the packet) → subtest 1+5 FAIL with
  serial-identical `[first-fault] reason=vma-permission-denied … vma=
  [0x200001000,0x200385000) vma_flags=MappingFlags(0x0)` (same 0x384000
  length as OJ); subtests 2/3/4 OK.
- **GREEN verified**: fixed kernels `efeb9a98…`/`2d148645…` — repro RV
  6/6 + LA 2/2 completed runs `MMOVL status=OK failures=0`, zero
  unexpected SIGSEGV; only the intended negative controls fault.
- **Known pre-existing transition wedge** (NOT caused by the fix): 4/15
  repro runs + dma attempts wedged at the cagent→buildstorm transition
  (executor.rs:328 unwrap / cagent-script-exit / exec stall); RED kernel
  wedges identically (kernel-independent, C12/C13-recorded class).
- **Perf guard (dma-fallback): ENVIRONMENT-INCONCLUSIVE (user decision
  2026-08-15, no further retries)** — 35-stall matrix + decisive RED
  comparison (`dma-decisive-red-rv-2-…044144Z`, watchdog 872 s, cap 900
  s) show RED and GREEN stalling identically at the fragment phase:
  storm inherent ~787 s at low load (C10 run37zf) × load ~25 > any
  practical cap; the fix's storm-path cost is one exec-triggered
  sort_rebuild (split tails append ascending → tail rule never
  re-fires; fault path untouched).
- Cumulative gates DONE (2026-08-15): focused matrix 11/12 GREEN
  (wait4-chain-rv RED ×2 = pre-existing executor.rs:328 transition
  wedge, test never ran, kernel-independent); post-CAgent
  storage-contract dual-arch ALL-GREEN with cagent 10/10 bonus on both
  arches; feature-off `make -B all` byte-identical to the GREEN kernels
  (build determinism confirmed; the 21:39 memset.rs delta is a comment
  line); wiki-check 26/26; `git diff --check` clean; zero cfg-gated
  diag markers (runtime-gated `[first-fault]`/`[mmap-trace]` strings =
  C12/C13 production baseline; inert without `/.loader_trace`, which
  OJ images do not carry).
- LA OJ-shape closing run ONE-SHOT (13:04-13:41Z,
  `c14-la-ojshape-close-20260815T1304Z`): **RED (diagnostic)**.
  C11-class stale-VMA storm ELIMINATED (zero faults at the old
  addresses; build crossed the ~541 s storm point into HIR lowering).
  New fixed-PC storm at 0x223e04000 = rustc writes into memory it
  itself released via `mmap(PROT_NONE, MAP_FIXED)` (no RW re-map; the
  kernel's denial is Linux-consistent); 8286× handler-resume loop
  (`resuming signal`, SA_RESETHAND semantics — separate class, out of
  this fix's scope, recorded for follow-up).  Validator testcase 7/10
  = injected-loader_trace serial-interleaving artifact (C11 OJ has
  zero mmap noise; guest ran all 10, group exit 0).
- Next: Gate 2 — diff + checkpoint commit message for explicit
  authorization.  No commit / push / OJ / main without authorization.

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
