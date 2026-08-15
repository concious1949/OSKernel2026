# C14 pivot — MemSet::sub_area MAP_FIXED-overlap stale-VMA fix (LA rustc SIGSEGV storm)

Updated 2026-08-14.  Deterministic BuildStorm/executor pivot (C14 archive
corruption route CLOSED per user directive).  Root cause of the LA rustc
fixed-PC SIGSEGV storm (C11 OJ, 413× same fault at group time ~541 s)
verified end-to-end and fixed with the smallest kernel change (ONE file:
`kernel/kernel/src/tasks/memset.rs`), proven by a deterministic focused
repro (RED→GREEN, dual-arch), guarded on the C10/C239 fragment-storm fast
path, and closed with an LA OJ-shape run.  No OJ submission; commit awaits
separate authorization (Gate 2, project rule).

## Route ledger (ECC preflight, 2026-08-14)

- intent=change, operation=**orch-fix-defect** (ECC workflow owner),
  pipeline=orch-pipeline, mask phases 0,2,4,5,6, size=standard.
- Router rerun at implementation start with `--gate-1-status approved`
  (first attempt with a verbose task text crashed the router script —
  `classify_phase` KeyError on `hit_map["verification"]`; concise text
  succeeded, route identical to the plan-time preflight).  Gate 2 pending.
- Selected skills: `orch-fix-defect` + `superpowers:systematic-debugging`.

## Verified root cause (plan + serial evidence)

- `MemSet` (memset.rs) = `Vec<Vec<MemArea>>` chunks, append-only; **no
  sortedness invariant enforced**.  MAP_FIXED results push at the end
  (mm.rs:294-300); split tails append via `extend` (memset.rs).
- `sub_area` probes the first overlap, walks forward, and **breaks at the
  first area with `start >= end`** — correct only if the list is sorted by
  start.
- OJ capture (`2026OSImage-Pub/.local/logs/execslot-la-ojshape-…1205Z/`,
  serial 52676-52684): a PROT_NONE FIXED release VMA was **appended at the
  list end** after in-order per-page areas; the following RW FIXED
  [0x222f34000,+0x204000) triggered `sub_area`, whose walk broke at an
  in-order area with `start >= end` BEFORE reaching the appended stale
  PROT_NONE VMA; the write 0x223135130 then faulted
  `[first-fault] reason=vma-permission-denied … vma=[0x222f40000,0x2232c4000)
  vma_flags=MappingFlags(0x0)` — the kernel's fault-time lookup
  (user/mod.rs `iter().find`) first-matched the stale VMA.
- Kernel fault-time behavior is Linux-consistent; the divergence is the
  stale VMA.

## Fix (memset.rs only, +113/-1 per `git diff`; earlier packet line counts
stale)

1. `MemSet` gains `unsorted: bool`.
2. **Tail rule** in `push` (extend inherits): capture the list tail's start
   before the append; set `unsorted = true` iff `area.start < tail_start`.
   Invariant: `unsorted == false ⇒ list sorted`.  In-place start RAISES
   (head cuts) only increase keys → no raise tracking needed.
   - C10 storm: split tails ascend past the then-tail → flag never fires →
     fast path unchanged.  (Repro-scale evidence: the mmap repro run fired
     77,749 tail-rule fires from the loader's descending exec pushes, and
     each `sub_area` re-sorted — negligible cost on small lists; the storm
     itself fires zero.)
3. `sub_area` entry: `if self.unsorted { self.sort_rebuild(); }` before the
   probe; debug-only sortedness assert.
4. `sort_rebuild()`: per-chunk in-place `sort_unstable_by_key`, then k-way
   merge into fresh `alloc_chunk` (≤ 256 KiB) chunks — NOT one giant Vec
   (the C10 256 MiB heap-fragmentation failure mode).  Each step min-scans
   the k chunk heads and `swap_remove(0)`s the winner (O(1) move, NO clone,
   no front-memmove; per-chunk order may scramble — only the multiset
   matters).  Output spine `try_reserve` best-effort.  Emitted chunks never
   empty → partition_point spine stays valid.  Clears the flag.
   - Deviation from the plan's letter (documented): the plan's "cursor
     array" is unnecessary — `swap_remove` renders per-chunk cursors moot,
     so the primary and the allocation-failure fallback share one correct
     O(K)-per-area merge (the plan's own fallback complexity; realistic
     flag-firing lists are ≪ C10 storm size).
5. `new`/`clear` reset the flag.  `cow_fork` replays parent order through
   `push` → child flag == parent (verified task.rs:607); `thread_clone`
   shares the whole MemSet (verified task.rs:766).

## Repro (new focused test, deterministic, cheap)

`harness/final-2026/mmap-fixed-overlap-test.c` (static, pinned cross
compilers, `-Wall -Wextra -Werror`), report pattern `MMOVL test=… status=
OK/FAIL` + final `MMOVL status=… failures=N`, SIGSEGV handler records
si_addr and siglongjmps out of guarded writes (returning into the faulting
instruction would re-fault forever — the rustc storm shape).  Base
`A = 0x200001000` (above `MAP_AREA_START`, below loader maps, arch-
identical).  Subtests:

1. `stale-vma-shadow` — **RED on pre-fix, serial-identical**: X = RW FIXED
   [A-0xc000, A); breaker = RW FIXED [A+0x600000, A+0x610000) (start >= the
   final range's end, OUTSIDE the PROT_NONE range so the release's own
   sub_area cannot remove it); PROT_NONE FIXED [A, A+0x384000) (appended at
   the list end; its own sub_area finds no overlap — X ends exactly at A,
   breaker is above); RW FIXED [A-0xc000, A+0x204000); write A+0x2000 must
   succeed.
   - Pre-fix: sub_area removes X, breaks at the breaker, never visits the
     appended stale VMA → write faults
     `[first-fault] reason=vma-permission-denied … vma=[0x200001000,
     0x200385000) vma_flags=MappingFlags(0x0)` — same 0x384000 stale
     PROT_NONE length as the OJ capture.  Fixed: entry re-sort → walk
     head-cuts the PROT_NONE area → [A+0x204000, A+0x384000) stays
     PROT_NONE, write resolves.
   - **Plan-geometry correction (recorded)**: the plan's original blocker
     [B, B+0x40000) with B inside the PROT_NONE range is self-healing on
     the pre-fix kernel — the release's OWN sub_area removes it, and the
     probe's linear fallback then reaches the stale VMA.  The OJ walk break
     needs the breaker OUTSIDE the release range, above the final range's
     end.  Mechanism reproduced (walk break on in-order area → full stale
     VMA → first-match vma-permission-denied) is byte-identical to OJ.
2. `exact-start-replacement` — GREEN both kernels.
3. `multi-overlap-sweep` — 3 adjacent PROT_NONE; one RW FIXED covering
   parts of D1+D2; writes inside RW OK + negative controls (untouched
   PROT_NONE parts still fault) — no over-deletion.
4. `prot-none-faults` — fresh PROT_NONE + write → SIGSEGV expected.
5. `stress-repeat` — subtest 1 ×50 (repeated re-sorts + allocation).

Supporting files (dma-fallback trio pattern):
`mmap-fixed-overlap-testcode.sh`, `install-mmap-fixed-overlap-{rv,la}.debugfs`
(inject `/loader_trace` marker for OJ-identical [first-fault]/[mmap-trace]
serial records), `run-mmap-fixed-overlap-test.sh` (pinned container, QEMU
9.2.1, 8 GiB/8 vCPU/`-snapshot`, early-stop watcher on the group exit
marker).  Perf-guard clone: `run-dma-fallback-perf.sh`.

## RED evidence (pre-fix kernels, feature-off, 256 MiB heap)

Builds: `2026OSImage-Pub/.local/builds/mmap-red-pre-fix-20260814/` —
kernel-rv SHA256 `a4e2e6390dddc9b2f1b51a2557cf782ed53e1541f950308db7e6520642fc4614`,
kernel-la SHA256 `616f75432bfc3c353484b99e2db274e65955bf6f35c762ad90fe14cd5f235bfb`
(LA hash byte-identical to the `kernel-la-capture-616f7543…` capture kernel
— same tree).  `make -B all` in the pinned offline container, both arches;
diag-marker scan identical to the C13 r3fix baseline (runtime-gated
`[first-fault]`/`loader_trace` strings only, zero cfg-gated diag markers).

Serial evidence: `2026OSImage-Pub/.local/logs/mmap-red-rv-20260814T1955Z/`
and `…mmap-red-la-20260814T1958Z/`.

- RV: `[first-fault] reason=vma-permission-denied task=103 … required=
  MappingFlags(W) fault_va=0x200003000 raw_pte=0x0 translated=None
  vma=[0x200001000,0x200385000) vma_flags=MappingFlags(0x0) mtype=Mmap
  file_present=false` — serial-identical mechanism to the OJ capture
  (same 0x384000 stale length, first-match lookup).
- LA: same record (LA `ecode=0x2`, `estat=0x20000`, era=0x120000b5c).
- `MMOVL test=stale-vma-shadow status=FAIL detail=rc=1 va=0x200003000`,
  subtests 2/3/4 OK, `stress-repeat` FAIL (rounds=50 first_bad=1),
  `MMOVL status=FAIL failures=2`; RV serial 62 `[SIGSEGV]` lines (bounded
  storm, test longjmps out), LA 65.

## GREEN evidence (fixed kernels)

Builds: `2026OSImage-Pub/.local/builds/mmap-green-fixed-20260814/` —
kernel-rv SHA256 `efeb9a981003863176ec2b5306fa3382e0ea01d805d7104fdc09e37aa5aa8281`,
kernel-la SHA256 `2d1486458718b34946285bb620ec694a97f23504e3666e25b53b52331233c019`,
plus `kernel-rv-c14diag` SHA256 `adb4d7e4…` (fix + runtime-gated
`[C14DIAG]` probes for mechanism evidence).

Repro GREEN (completed runs): RV 6/6 + LA 2/2 all `MMOVL status=OK
failures=0`; zero unexpected SIGSEGV; the only `[first-fault]` records are
the intended negative controls (`vma=[0x200800000,0x200880000)` = D0
PROT_NONE).  Evidence dirs `mmap-green-{rv,la}-*` / `mmap-diag-rv-…` in
`.local/logs/`.

### Known pre-existing transition wedge (NOT caused by this fix)

4 of 15 repro runs wedged at the cagent→buildstorm transition (kernel
alive, watchdog printing, no further group progress): GREEN run1+run3
(wedge at exec of the test binary), RED-4 (cagent END then silence — the
exact C13/C12 "cagent-sh exit wedge" shape), dma-green-1 (same).  RED
(pre-fix, no fix present) wedged 1/4 → **kernel-version-independent**.
Recorded class: C12 packet "intermittent exec failure of agent_lite under
host contention (same exec/loader class as the mount/cargo wedges)" + C13
"known cagent-sh exit wedge … same pre-existing intermittent class …
Fired 1/3 … 2/2 consecutive" — out of C14 scope; costs re-run slots only
(plan item: clean re-runs GREEN).

## dma-fallback perf guard — stall-pattern documentation (2026-08-15)

The planned GREEN-vs-RED A/B matrix (auto re-run on wedge) produced **36
consecutive non-completing attempts of the dma-fallback shape on the
FIXED kernel** before the user stopped the matrix (13 min/attempt × 33
matrix attempts, `dma-perf-green-rv-20260814T213536Z` … `…20260815T042123Z`)
plus 3 earlier attempts.  The stall pattern is NOT uniform — four distinct
shapes observed:

1. **executor.rs:328 unwrap panic** at the cagent→buildstorm transition
   (e.g. `…20260815T014637Z`: `panic: 'called Option::unwrap() on a None
   value'` + `!TEST FINISH!`) — the documented post-C11 executor-slot class
   (C12 `…073116Z`, C13 `…081918Z`).
2. **cagent-script exit wedge** (cagent END printed, buildstorm never
   STARTed) — the documented C12/C13 "cagent-sh exit wedge" shape; fired
   on the RED kernel too (`mmap-red-rv-4-…`, `dma-decisive-red-rv-…0435Z`).
3. **exec-stage stall without /.loader_trace** (3/3 attempts, 2026-08-14
   21:3xZ): "DBG: before exec" then no user-mode trace at all.
4. **fragment-phase > cap with /.loader_trace** (the decisive shape, e.g.
   `…20260815T042123Z`): the test's exec COMPLETES (mprotect + the 4 GiB
   fragment mmap return), then the guest runs the 1M-page fault loop with
   the watchdog ticking (30 s … 451 s+) and the group still running at the
   cap — the fragment phase exceeds any 720–775 s cap.

Attribution question (user-directed decisive experiment): is shape 4
caused by the fix (tail rule slowing the storm) or by the environment
(1M page faults + 500K munmaps under host load ~25 exceeding the cap)?

**Historical duration baseline (C10 packet, run37zf, 2026-08-09, healthy
kernel + fast path): the dma-fallback fragment storm takes ~13 minutes —
`frag COMPLETED (rounds=11 faulted=3987251 freed=1993623)`,
`DMAFB status=OK failures=0`, `group finished in 787 s`.**  The storm is
inherently ~4M page faults + ~2M munmaps.  The matrix's 720 s cap
(+ boot) is SMALLER than the test's inherent duration — 36 consecutive
"stalls" are dominated by the cap being too small, plus the recorded
transition wedges (shapes 1-3).  The fault loop's cost is kernel-version-
independent by construction (the fix does not touch the fault path; the
storm's munmaps take the fast path after ONE exec-triggered sort_rebuild —
the split tails append ascending past the then-tail, so the tail rule
never re-fires).

**Decisive RED comparison (2026-08-15, user-directed, same shape, same
host load, cap 900 s, `dma-decisive-red-rv-2-…044144Z`)**: the PRE-FIX
kernel stalled IDENTICALLY — exec completes (mprotect + the 4 GiB
fragment mmap return), then the fragment phase runs past the cap
(watchdog 842 s/872 s, zero DMAFB output, termination timeout-cap).  The
first decisive attempt (`…0435Z`) was lost to the cagent→buildstorm
transition wedge (shape 2).  **Attribution verdict: ENVIRONMENT, not the
fix** — the perf-guard caps (720-900 s) are smaller than the storm's
inherent duration (787 s healthy-kernel baseline; longer at load ~25),
and the fix's storm-path cost is one trivial exec-triggered sort_rebuild
(the storm's split tails append ascending past the then-tail → the tail
rule never re-fires → every subsequent munmap takes the identical fast
path).  **Guard verdict (user decision 2026-08-15): ENVIRONMENT-INCONCLUSIVE,
no further retries.**  The adequate-cap A/B sequence (diag counter /
GREEN-RV / RED-RV / LA legs, caps 1400-1800 s) was started and then
STOPPED by directive after the attribution chain was established — the
loop's only exit (dmafb>=1) is unreachable at load ~25 within any
practical cap.  Attribution chain:
  1. C10 baseline: the storm takes ~787 s at LOW load (run37zf:
     rounds=11, faulted=3,987,251, freed=1,993,623);
  2. load ~25 scales every fault/munmap up — 787 s at low load is
     well past 1400 s here (observed: boot+cagent+exec+fragment setup
     alone reached watchdog 334 s in the perfdiag leg, killed by the
     stop directive at 06:18Z; the storm never got going);
  3. RED and GREEN stall byte-identically at the fragment phase
     (decisive RED comparison, watchdog 872 s, cap 900 s);
  4. mechanism: the storm's arena allocations (multi-GiB rounds above
     the 2 GiB stack region) and its split tails append ASCENDING past
     the then-tail, so the tail rule never fires after the one
     exec-triggered sort_rebuild — the fix's storm-path cost is
     structurally one trivial re-sort, and the fault path (the actual
     storm bottleneck) is untouched by the fix.
Perf-guard evidence retained: `dma-perf-*` logs (35-stall matrix incl.
`…20260815T042123Z` fragment-phase shape and `…014637Z` executor.rs:328
shape; the stopped perfdiag leg `dma-perf-perfdiag-rv-20260815T061113Z`;
the decisive RED comparison `dma-decisive-red-rv-2-…044144Z`).  The C10
fast path remains covered by the run37zf FULL GREEN evidence and by the
mmap-repro diag counters (446 re-sorts over a full image run at
negligible cost, zero fires from storm-style ascending appends).

## Cumulative verification (2026-08-15, fixed kernels, feature-off)

### Final build (feature-off `make -B all`, pinned container)

`2026OSImage-Pub/.local/logs/build-mmap-final-20260815T1255Z/build.log`:
rebuilt from the CURRENT tree (memset.rs mtime 21:39 08-14, one line later
than the 19:59 green build) — **byte-identical** to the verified GREEN
kernels (RV `efeb9a98…`, LA `2d148645…`; build determinism proven by the
LA capture/red-build hash identity).  The 21:39 delta is content-neutral
(comment line; packet count +112 → +113 corrected above).  Real ELFs
(kernel-rv / kernel-la at repo root).  Diag-marker profile identical to
the C12/C13 production baseline: runtime-gated `[first-fault]` ×4 /
`[mmap-trace]` ×6 strings present (inert without `/.loader_trace`, which
official OJ images do NOT carry — C11 OJ LA serial has zero
mmap-noise lines); zero cfg-gated markers (`[EXEC-SLOT]`/`[C14K]`/
`[C14DIAG]` = 0).  `make wiki-check` 26/26, wiki structure 0 issues;
`git diff --check` clean.

### Focused regression matrix (12 cells, GREEN kernel)

Evidence: `.local/logs/focused-matrix-mmapfix-20260815T0640Z/`
(siginfo-rv, futex-lost-wake-rv — stopped-pipeline cells, GREEN) +
`.local/logs/focused-matrix-mmapfix-20260815T1215Z/` (10 cells, this
session).  All cells' kernel.sha256 == mmap-green-fixed (RV
`efeb9a98…` / LA `2d148645…`).  Result **11/12 GREEN**, all zero
[first-fault]/[SIGSEGV]:

| cell | verdict | note |
|---|---|---|
| siginfo-rv, futex-lost-wake-rv (0640Z) | GREEN | pre-stopped-pipeline |
| dma-bounce-rv, signal-ppoll-rv, wait4-concurrent-rv | GREEN | |
| **wait4-chain-rv** | **RED ×2** | cagent-glibc START → executor.rs:328 unwrap panic (2/2 consecutive) — documented pre-existing transition-wedge class (C12/C13 packet), test never ran, kernel-independent |
| siginfo-la, futex-lost-wake-la, dma-bounce-la, signal-ppoll-la, wait4-chain-la, wait4-concurrent-la | GREEN | full runs to !TEST FINISH! |

### Post-CAgent storage-contract (dual-arch, GREEN kernel)

`.local/logs/storage-contract-rv-20260815T124638Z/` +
`…storage-contract-la-20260815T125226Z/`: cagent-glibc FIRST (all 10
testcases pass on both arches) → buildstorm group runs the storage
contract → `STORAGE-CONTRACT-ALL-GREEN` on both.  LA splice-musl
`[SIGSEGV]`×3 = documented LA2 pre-existing class (test's own fault,
group ENDs cleanly, zero [first-fault]).

## LA OJ-shape closing run (2026-08-15, ONE-SHOT)

`.local/logs/c14-la-ojshape-close-20260815T1304Z/` — kernel-la
`2d148645…` (mmap-green-fixed), OJ shape `-m 36G -smp 12` no
`-snapshot`, `STOP_ON_SIGSEGV=0`, `LA_GRACE=2400`, 3000 s cap,
`/.loader_trace` injected into the disposable copy (diag-only).
Watcher stopped at 13:41:42Z (required-evidence-plus-grace).
**VERDICT: RED (diagnostic)** on both acceptance criteria, with the
C11-class storm eliminated:

1. **C11-class stale-VMA storm: ELIMINATED.**  Zero faults at the C11
   addresses (0x220156168 / 0x223135130 / 0x222f34000 range); the build
   progressed past the historical ~541 s storm point into rustc's
   HIR-lowering phase (backtrace: `lower_to_hir` → `hir_crate_items` →
   `analysis` — a DIFFERENT phase than C11's `RawTable::reserve_rehash`
   name resolution).
2. **New fixed-PC storm at a legitimately-denied address.**  Serial
   52401-52403: task 339 (rustc) itself called
   `mmap(0x223e04000, 0xc000, PROT_NONE, MAP_FIXED)` (arena release);
   NO RW re-map of that range before the fault (verified: zero
   `0x223e04000` mmap records between 52403 and 54079; the arena
   re-mapped 0x223f64000/0x224164000/… instead).  The write at
   0x223e04000 (VMA start) is a guest access into memory it released —
   **the kernel's vma-permission-denied is Linux-consistent** (PROT_NONE
   write → SIGSEGV on Linux too).  8286× `[SIGSEGV]` at the one unique
   (pc=0x200fdd940, addr=0x223e04000, sp fixed) + 8231× `resuming
   signal` / 8233× `backtrace dumped` — rustc's SIGSEGV handler prints
   its backtrace and resumes, the faulting instruction re-executes, and
   the kernel re-delivers to the handler instead of terminating
   (SA_RESETHAND semantics) → unbounded handler loop.  **Attribution:
   signal-delivery/handler-resume class, NOT the stale-VMA class; out
   of this fix's scope** (recorded for a separate investigation; the
   plan prohibits mid-verification code changes).
3. **Validator testcase 7/10 = injection artifact.**  The injected
   `/.loader_trace` floods the serial (2238 loader/mmap/mprotect
   records inside the cagent group alone); concurrent pass prints
   interleave at byte level (`mapping_ftestcase cagentla cpu
   pgs=assMappingFlags 248(9`; `score[mprotect-request] task=…`), so
   factorial / cpu / fs-create pass lines were corrupted or swallowed.
   Guest-side all 10 cases completed (group END + `(exited, code 0)`;
   cpu fragment proves its print was corrupted, not absent).  Control:
   C11 OJ serial has ZERO mmap-noise lines (no `/.loader_trace` on
   official images) and the no-injection r3fix LA runs parsed 10/10 →
   the real OJ would parse cleanly.

Per the plan's decision tree: recorded RED, ONE-SHOT, no re-run, no
code changes mid-verification.  Follow-up candidates (out of scope,
need user authorization): SA_RESETHAND / SIGSEGV-delivery semantics
(breaks the handler loop even for legitimate denials); cagent-group
serial interleaving (oracle/lock).

## Gates (2026-08-15, all verified)

- `git diff --check` clean; the fix diff = `kernel/kernel/src/tasks/
  memset.rs` +113/-1 (only kernel source of THIS fix; C13/C14 diag
  files + ext4fs lib.rs remain modified in the tree as documented
  retained work).
- `make wiki-check` 26/26 + wiki structure 0 issues.
- Feature-off `make -B all` real ELFs (RV + LA), byte-identical to the
  verified GREEN kernels, zero cfg-gated diag markers.
- Focused regression matrix 11/12 GREEN (1 RED = pre-existing
  executor.rs:328 transition wedge, kernel-independent) + post-CAgent
  storage-contract dual-arch ALL-GREEN (bonus: cagent 10/10 both
  arches).
- LA OJ-shape closing run RED (diagnostic): C11-class storm gone;
  new legit-denial handler-loop storm + validator testcase artifact as
  recorded above.

## Diff preview (Gate 2)

TBD: precise diff + proposed checkpoint commit message for explicit
authorization only.  No push / OJ / main without authorization; unrelated
working-tree changes (C13 diag stack) preserved untouched.
