# LA OJ-shape closing-run storm — MemSet::sort_rebuild swap_remove scramble

Updated 2026-08-15.  Deterministic attribution (no QEMU) of the second LA
rustc fixed-PC SIGSEGV storm recorded on the C14-fixed kernel
(`2d148645…`, run `c14-la-ojshape-close-20260815T1304Z`, 13:04-13:41Z).
**The fault-time kernel VMA state was NOT Linux-consistent** — the
kernel's own stale VMA caused it (the plan's prior "allocator-state
divergence" hypothesis is disproven).  Root cause: the C14 fix's own
`sort_rebuild` k-way merge scrambles the list it claims to sort.

## Route

- Phase 0 of the approved plan (LA storm sequence replay attribution).
- Method: offline replay of the task=339 mmap/mprotect stream from
  `serial.log` through a verbatim Python model of the kernel's MemSet
  algorithms (memset.rs + syscall/mm.rs logic).  No QEMU, no builds.

## Evidence

Evidence sources: `2026OSImage-Pub/.local/logs/c14-la-ojshape-close-20260815T1304Z/serial.log`
(291,768 lines; storm onset serial 54079-54086).  Tooling:
`harness/final-2026/analyze-mm-replay.py` (state-machine replay) and the
model used here (verbatim port, kept at
`harness/final-2026/model-memset-replay.py`).

### 1. Reproduced task=339 address-space history (storm region)

| serial | op | range | result |
|---|---|---|---|
| 50692 | `mmap(NULL, PROT_NONE, 56 MiB)` arena reserve | [0x222600000, 0x225e00000) | ok |
| 51660 | `mmap(MAP_FIXED, RW, 7 MiB)` carve | [0x223b84000, 0x224288000) | ok |
| 52401 | `mmap(MAP_FIXED, PROT_NONE, 48 KiB)` free | [0x223e04000, 0x223e10000) | ok |
| 54001 | `mmap(MAP_FIXED, RW, 112 KiB)` re-alloc | [0x223df0000, 0x223e0c000) | ok (REPORTED) |
| 54004 | `mmap(MAP_FIXED, RW, 16 KiB)` re-alloc | [0x223e0c000, 0x223e10000) | ok |
| 54079+ | write 0x223e04000 | — | SIGSEGV ×8286 |

At L54001 the kernel reported success for the RW re-map covering
[0x223e04000, 0x223e0c000), but the fault-time VMA lookup still found
`vma=[0x223e04000,0x223e0c000) vma_flags=MappingFlags(0x0)` — the leftover
of the L52401 PROT_NONE VMA after L54004's tail cut.  On Linux the L54001
re-map would have replaced the PROT_NONE VMA and the write would succeed.

### 2. Root cause — `sort_rebuild` (memset.rs:182-218, C14 fix)

The k-way merge picks the min-start chunk head and removes it with
`swap_remove(0)`.  `Vec::swap_remove(0)` replaces the removed head with
the chunk's LAST element — scrambling the chunk's order, so the next
min-head pick can emit elements out of start order.  The merge then
clears `unsorted = false`, declaring the list sorted.

Model measurements on the real stream:

- L51605 sub_area entry: `SORT_REBUILD … inversions=5567 areas=5571`
- L54003 sub_area entry (storm trigger): `inversions=6224 areas=6228`
- the L54003 walk visited **2132 areas** and broke at an in-order area
  (`start >= end`) without ever visiting the stale PROT_NONE VMA
  [0x223e04000, 0x223e10000)
- the walk then pushed the new RW VMA via `extend` (descending append →
  `unsorted = true` again), and the fault-path `partition_point` (user/
  mod.rs:63-78 — runs WITHOUT any unsorted check) first-matched the stale
  PROT_NONE VMA: `vma-permission-denied`, byte-identical to the kernel's
  own `[first-fault]` record.

### 3. Counterfactual (fix hypothesis verified)

Same replay with `sort_rebuild` changed to pick the MAX-start chunk tail
and `pop()` it (order-preserving, O(1)) and then reverse chunks +
chunk contents: the L54079 fault lookup finds
`[0x223df0000,0x223e0c000) MappingFlags(U | R | W)` — the write succeeds,
final state all-RW, no storm.  The fix is therefore: pop-from-max-tail +
reverse.

### 4. Relationship to the C11-class storm (old capture)

`execslot-la-ojshape-20260814T1205Z` serial 52676-52684 (pre-fix kernel
`a4e2e639…`/`616f7543…`): the ORIGINAL bug — appended stale PROT_NONE VMA
+ walk break, no sort_rebuild existed.  The closing-run storm is the C14
fix's OWN regression: the scramble re-introduces the exact walk-break
failure mode the fix was supposed to eliminate, plus a broken
partition_point spine (fault-path stale first-match).

### 5. Performance side effect

The scrambled walk visits ~1500-2100 areas per small MAP_FIXED — the LA
timed build slowdown on the fixed kernel (37 min run vs ~541 s storm
point crossed but never completing COMPILE).

## Phase-0 supplement: non-FIXED placement latent divergence (2026-08-16)

The plan checklist item (a) is fully closed: the non-FIXED placement
(`get_last_free_addr` = max non-stack end, mm.rs:162-172 + 217-225) has
two LATENT Linux-semantics gaps, neither storm-related, neither observed
in the OJ stream (placement-overlap list empty after modeling silent
munmaps):
1. No upper bound: `mmap(NULL, …)` grows upward from MAP_AREA_START
   (8 GiB) with no ceiling check.  Cumulative placements > ~248 GiB
   (sv39 user top 0x4000_0000_00) map beyond the user range — the access
   faults instead of `mmap` returning ENOMEM (Linux returns ENOMEM).
   Unreachable in the contest shape (the stack sits at ~2 GiB, BELOW the
   mmap base — the growth never collides with it; no shm above).
2. The EINVAL-on-overlap branch (mm.rs:217-225) fires only if the
   max-end region overlaps an existing VMA — impossible while the list
   is consistent (the max end is the topmost point), so the branch is
   effectively dead code.  Repro design if ever needed: none practical
   below the sv39 ceiling.
Recorded for completeness; no kernel change warranted (the official
tests do not exercise either path).

## Divergence-point verdict vs plan checklist

- (a) 64 MiB non-FIXED PROT_NONE reserve placement: NO divergence —
  placements (L50692 56 MiB, L52452 64 MiB) selected free addresses
  (model placement-overlap list empty after modeling silent munmaps; the
  same-address double-select at L17500/17502 is top-down re-use after a
  silent munmap — Linux-consistent).
- (b) munmap: NO divergence (none in stream; silent-by-design).
- (c) mprotect: NO divergence (split semantics match; only the list order
  under it is broken by the scramble).
- (d) brk/sbrk: NO divergence (not in stream).
- (e) **sub_area fix boundary: DIVERGENCE — the fix's own sort_rebuild
  is incorrect** (swap_remove scramble; `unsorted=false` on an inverted
  list).  This is the root cause.

## Fix (ONE file, kernel/kernel/src/tasks/memset.rs)

`sort_rebuild`: replace the min-head `swap_remove(0)` merge with a
max-tail `pop()` merge (emits descending; reverse each output chunk and
the chunk order to restore ascending).  Same O(k) per pick, same chunk
sizes, no clone, no front-memmove, never-empty chunks, spine monotonic.

## Repro design (focused, model-validated before QEMU)

Two-phase design process (both recorded):

1. **Synthetic arena pattern** (first attempt): reserve + scattered 4 KiB
   MAP_FIXED RW carves + release/remap/write.  Model-validated on the
   Python-LCG stream (buggy STALE / fixed RW at N=5000, seed 7), but the
   QEMU RED run (`srsb-red-rv-20260815T1810Z`) did NOT fault — the C
   test's uint32-wrapping LCG produces a different position set than the
   Python 31-bit-masked LCG, and on the real position set the model also
   finds RW (scramble shape differs: single-page carves leave the list
   with 1 inversion — the in-place reserve trim walks self-correct; the
   storm's 5567-6224-inversion state needs mixed-size interleaved carves).
   Recorded as diagnostic evidence (kernel behaved Linux-consistently on
   that pattern; the write resolved).

2. **Storm-stream replay** (final design, model-validated end-to-end):
   `sortrebuild-scramble-test.c` is GENERATED from the closing-run serial
   itself — the task=339 syscall stream L17500-L54079 (7239 anonymous
   mmap ops + 1 mprotect, all MAP_FIXED at their recorded addresses) as a
   static table; the test replays the table, then writes 0x223e04000.
   Model verdict on the reconstructed table: BUGGY lookup finds the stale
   `[0x223e04000,0x223e0c000) PROT_NONE` (fault), FIXED finds the RW
   remap (clean).  The stream is self-contained (the model reproduces the
   fault from L17500 with an empty start state).

Expected: buggy kernel SIGSEGV `vma-permission-denied` at 0x223e04000
(RED); fixed kernel clean write (GREEN).  Negative control: write at
0x22b401000 (untouched 64 MiB reserve, PROT_NONE on both kernels) must
fault on both.  Runner: `run-sortrebuild-scramble-test.sh` (pinned
container, QEMU 9.2.1, 8 GiB/8 vCPU/`-snapshot`, TIMEOUT 700 s — 7240
syscalls at scrambled-walk cost).

## RED/GREEN evidence (dual-arch, verified 2026-08-15)

- RED (buggy kernel = the C14-fixed kernel containing the scramble bug:
  RV `efeb9a98…`, LA `2d148645…`): `srsb-red-rv-…1945Z` (RV) and
  `srsb-red-la-…2030Z` (LA) — `SRSB test=storm-write status=FAIL rc=1
  va=0x223e04000` with the **byte-identical stale fault** `[first-fault]
  reason=vma-permission-denied … fault_va=0x223e04000 vma=[0x223e04000,
  0x223e0c000) vma_flags=MappingFlags(0x0)` (the closing-run storm shape,
  exactly); control `unmapped-faults OK`.
- GREEN (fixed kernel RV `2ee3a8f3…` / LA `5e3c5cff…`, build log
  `build-srsb-fixed-…1905Z`): `srsb-green-rv-…2010Z` and
  `srsb-green-la-…2110Z` — `SRSB status=OK failures=0`; storm write
  resolves, control faults `vma-missing`.  No EXEC-SLOT lines (verified
  the correct kernel booted).
- Diagnostic runs: `srsb-red-rv-…1810Z` (synthetic-pattern repro passed
  on the buggy kernel — the single-page carve shape + Python/C LCG
  mismatch; recorded, superseded by the storm-stream replay).
- Fixed-kernel build: `2026OSImage-Pub/.local/logs/build-srsb-fixed-…1905Z`
  (feature-off `make -B all`, byte-identical check pending at Phase-2 end).

## Phase-2 ladder (2026-08-15/16)

1. RED/GREEN repro dual-arch: DONE (above).
2. Focused matrix: LA 6/6 ALL-GREEN in the first pass
   (`focused-matrix-srsbfix-…2140Z`, kernel-la `5e3c5cff…` — VALID).
   RV-side results in `…2140Z` + retry `…2210Z` are INVALID for the
   feature-off gate: `srsb-fixed-kernels-20260815/kernel-rv` was copied
   AFTER the execslotdiag build overwrote the release target — the RV runs
   used the execslotdiag kernel `b69acc17…` (behavior-invariant by design,
   but NOT the feature-off candidate).  RV matrix REDO in flight on the
   correct feature-off `2ee3a8f3…` (`focused-matrix-srsbfix-rv2-…0045Z`).
3. Storage-contract: LA ALL-GREEN VALID (`…2310Z`, `5e3c5cff…`); RV
   (`…2300Z`) ran the diag kernel — REDO on `2ee3a8f3…` after the matrix.
4. SIGILL: LA all-OK VALID (`sigill-la-srsbfix-…0010Z`); RV 8/8
   (`sigill-rv-srsbfix2-…0000Z`) ran the diag kernel (3 EXEC-SLOT lines
   present) — REDO on `2ee3a8f3…`.
5. execslotdiag v2 capture (Phase 1, `execslot-capture-…2200Z`): wait4-
   chain-rv GREEN, zero abnormal-slot fires (9th attempt) — per the
   decision table no executor fix without an abnormal-slot capture.
6. Wedge-class analysis (Phase 1, 2026-08-16): the cagent→buildstorm
   transition wedge has THREE sub-classes, all pre-existing (grep over
   all logs, none caused by C14b):
   (a) stall — the buildstorm group starts, the testcode never prints
       (watchdog "still running at 210s"); most common.
   (b) `executor.rs:328` `Option::unwrap()` — the C11/C12/C13-recorded
       class (C14 matrix wait4-chain-rv).
   (c) buddy-allocator garbage-pointer dealloc panic (lib.rs:113
       `index out of bounds: len 1048576, index ~2^53..2^57 garbage`) —
       found in C10 `mb-diag-rv-20260809`, C12 `focused-regression-
       20260812T081918Z`, C13 `focused-matrix-c13fix-…`, `ojshape-r3fix-
       rv-3`, `focused-dma-control-ramfsfix`, `focused-matrix-final-
       eintr2-20260810`, and once in this round (`srsbfix-rv2…
       wait4-concurrent-rv`) — 7 prior occurrences, all RV, all in the
       cagent-group-start window: the C11 libcore-archive corruption
       family (root cause OPEN per the C11 packet), NOT a C14b effect.
   Phase-1 verdict unchanged: no executor fix without an abnormal-slot
   capture; the allocator-corruption class stays OPEN (C11-adjacent).
6. RV OJ-shape ONE-SHOT (first ever, `c14b-rv-ojshape-20260816T0510Z`,
   `2ee3a8f3…`, load ~54 tagged): TOOLCHAIN ok + MINIBUILD ok +
   **BUILDSTORM_BEGIN mode=multi — the RV COMPILE started cleanly** with
   zero panic/EXEC-SLOT/first-fault in the timed window; none of the three
   wedge classes; the C11 OJ 363-s executor panic did NOT recur.  Validator
   RED only on the known serial-interleaving testcase artifact (8/10).
7. LA OJ-shape ONE-SHOT (`c14b-la-ojshape-close-20260816T0545Z`,
   `5e3c5cff…`, LA_GRACE 2400, load ~57 tagged): **validator GREEN 11/11
   (testcases 10/10, judge 10/10 — the closing run was 7/10)**; **zero
   first-fault/SIGSEGV over the full 42-min run — the closing-run storm
   point (~36-40 min, 8286× resume loop) crossed cleanly, the storm is
   GONE on the OJ shape**.  The timed COMPILE started (BUILDSTORM_BEGIN)
   but the build aborted at the first crate (compiler_builtins) on
   `fatal runtime error: assertion failed: output.write(&bytes).is_ok()`
   — a rustc stdout-write failure (user-space EPIPE-class; the image had
   5.9 GiB free — not ENOSPC; zero kernel panics; the ext4/pipe write
   failure stays in the C11-adjacent OPEN class).  No auto re-run (user
   rule).
8. feature-off byte-identical + wiki-check: DONE (2026-08-15/16).
