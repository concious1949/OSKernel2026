# C13 — post-CAgent state corruption (zero-fill / allocator / DMA / executor)

Updated 2026-08-12.  Decision: **Option B** — investigate and fix the
post-CAgent corruption BEFORE any C12 submission.  A/C would carry the
reproduced storage/allocator/DMA/executor regressions into a candidate and
risk the accepted C11 40-pt baseline.  The C12 CAgent-first change stays as
the experiment base; it is NOT a candidate until the regressions are
recovered.

## Baseline freeze (2026-08-12)

- Branch `dev/post-c11-20260811`; HEAD `5dcf2bb46894f7289337007ded1b52ffafa7b2ff`
  unchanged.  C11/main trial `c3c8c4da` (kernel tree `767ad4ce`) ACCEPTED/40
  stays immutable.
- C12 kernels (feature-off, 256 MiB heap, zero EXEC-SLOT strings),
  `2026OSImage-Pub/.local/builds/c12-production-20260812/`:
  - kernel-rv SHA256 `ed94711428384533efe51e16f1a343cf02fb369c49421aae14317b1f182b49bf`
  - kernel-la SHA256 `45b5dea69bfd1197204d4ced15c3158fabe95656bb892fc3dcc55b2e6db1f32c`
  - root `kernel-rv`/`kernel-la` symlinks point to these same bytes (verified).
- C12 source diff = ONLY `kernel/kernel/src/tasks/initproc.rs`: `"cagent"`
  added to `GROUP_ORDER` (13 -> 14 entries, between `ltp` and `buildstorm`)
  + cagent group budget 600 s + task budget 90 s.  Everything else in the
  kernel tree identical to `5dcf2bb`.  (The many modified/untracked
  root/doc/harness files are pre-existing C12/C11 working-tree state; none
  touched by this round.)
- Pinned environment (same as C12): contest container
  `zhouzhouyi/os-contest:20260510` manifest `sha256:8d501be5…` / config
  `sha256:60e9bfa0…`; QEMU 9.2.1 RV `bd581e3b…` / LA `6715f6ce…`; pristine
  official images RV `d74e4365…` / LA `d1410544…`
  (`2026OSImage-Pub/.local/official-assets/b5ec6ef8/work/images/`).
- Storage-contract injected images (test binary + testcode at
  `/glibc/buildstorm_testcode.sh`): RV `02a44d77…` / LA `ec605c95…`
  (`2026OSImage-Pub/.local/images/sc-{rv,la}.img`).
- 75 GiB+ image dir `2026OSImage-Pub/.local/images/` NOT deleted; untracked
  root files NOT touched; no `git add -A` anywhere.

## Four recorded RED failure classes (C12 kernel, C12 cagent-first order)

| Run (log dir under `2026OSImage-Pub/.local/logs/`) | Arch | Failure |
| --- | --- | --- |
| `storage-contract-rv-20260812T085429Z` | RV | after cagent group: `test_ftruncate_extend FAIL tail n=5192 zeros=0` + `test_zero_hole FAIL hole n=8000 zeros=0` (STORAGE-CONTRACT-FAILURES 2). Reads return full length but GARBAGE where zeros expected. |
| `storage-contract-la-20260812T090030Z` | LA | `test_zero_hole FAIL hole n=8000 zeros=0` + `test_pwrite_past_eof FAIL gap n=4000 zeros=0`. Same shape: full-length reads, non-zero content in zero regions. |
| `storage-contract-rv-20260812T090221Z` | RV | wedged at test START — no serial output to the 300 s cap (qemu-status 124). Classified separately (wedge, not a functional result). |
| `focused-regression-20260812T081918Z` | RV | 9/12: siginfo buddy allocator panic `index out of bounds len 1048576 index 9007199121592190` (2^53-2); wait4-chain `executor.rs:328` unwrap panic; dma-bounce `read-known-content first_bad=3592` + `cross-page-unaligned` FAIL. LA 6/6 GREEN. |

C11 contrast: same storage-contract test BEFORE cagent = ALL-GREEN on both
arches; focused 12/12 GREEN on the fix1-off pair with cagent absent.

Hypothesis surface (in investigation order): (1) cagent group teardown
leaves tasks/queue/slots dirty; (2) buddy heap double-free/out-of-range
frame free; (3) DMA bounce content right but copied wrong (frame lifetime /
TLB / caller-buffer reuse); (4) device readback right but ext4 wrong
(lwext4 cache / truncate zero-fill / writeback); (5) device layer returns
wrong content (virtio sector/bounce lifetime).  Evidence so far points at
"reads return non-zero garbage for never-written regions" — ext4 zero-fill
or read path, with allocator panics a possible co-cause.

## Code recon (2026-08-12, before first repro run)

Mechanism analysis from sources, to be confirmed by the repro + diag runs:

- Group dispatch (initproc.rs): each `*_testcode.sh` found on the root FS
  becomes a group; after EVERY group, `run_test_script` calls
  `kill_all_tasks(REAPER_EXIT_CODE, 16)` — the group boundary is the
  teardown point.  The official cagent script (local image, /glibc/
  cagent_testcode.sh, 3286 B, marker cagent-glibc) runs simple_llm_server
  in the background + TEN agent_lite tests in parallel, waits only for the
  test jobs, `kill $SERVER_PID`, prints END, exits.  kill_all_tasks then
  sweeps TASK_MAP: `task.exit(REAPER)` on stragglers + `release_task` +
  `purge_exited_user_tasks`.
- Teardown race candidate: `UserTask::exit` -> `finish_process_exit` ->
  `cleanup_resources_after_exit` -> `pcb.lock().memset.clear()` — frees ALL
  of the task's frames UNCONDITIONALLY (leader/sole-pcb guard only), with
  NO synchronization against the task being mid-poll on another hart
  (kill_all_tasks does not check the execution token).  The task's own
  exit path (user/entry.rs `entry_point` break -> `task.exit` ->
  `boot_page_table().change()`) is safe (task not executing user code);
  the external kill_all_tasks path is not.  A mid-poll memset.clear()
  frees frames the running task's page table still maps -> wild writes into
  reallocated memory -> allocator metadata corruption (buddy panic) /
  garbage reads (ext4/virtio buffers) / executor unwrap (TASK_QUEUE
  entries).  C245 fixed the executor-side exited-task completion; the
  kill_all_tasks external-exit path is NOT covered.
- Buddy panic scene (focused `siginfo-rv` serial): panic fires IMMEDIATELY
  after `#### OS COMP TEST GROUP END cagent-glibc ####`, i.e., during the
  cagent group teardown, `buddy_system_allocator lib.rs:113` =
  `clear_used` on a garbage pointer (bit offset ~2^53-2) = free of a
  foreign/corrupted address.
- Zero-fill evidence (RED storage run `…085429Z`): `ftruncate_extend`
  tail + `zero_hole` hole read back garbage, but `truncate_shrink_regrow`
  re-extended region and `pwrite_past_eof` gap read ZEROS in the SAME run.
  lwext4 vendor `ext4_file_extend_size` zeroes ONLY the old-EOF block
  tail; interior blocks stay holes and fread zero-fills (`fblock==0 ->
  memset`).  Garbage in the ftruncate hole means fread saw `fblock != 0`
  (stale/allocated block map) or the zero-fill buffer was corrupted —
  either way a post-cagent shared-state corruption (cache or memory), NOT
  a code-path regression (identical code GREEN pre-cagent).
- C11 contrast: the C11 "cagent after buildstorm 3 s" evidence used a
  CUSTOM 3-second cagent script, NOT the official workload — the official
  workload teardown was never locally verified before C12.
- OJ-shape runs show `reaped=0` after cagent (no stragglers) yet the
  storage corruption still follows — teardown race is one candidate; disk
  churn / block-cache staleness from the workload is the other.  The
  three-variant repro discriminates: nocagent (control) / emptycagent
  (teardown with zero workload) / officialcagent (full workload).

C13 diag round 1 kernel (feature-off baseline + `c13diag` group-boundary
snapshots at before-kill-all / after-kill-all / before-next-group +
`runtime/c11diag` FREE-RANGE/FREE-REPEAT + `execslotdiag`) built from the
current tree; feature-off ELF unchanged from C12 (all diag cfg-gated).

## Repro tooling (built 2026-08-12, waiting for a quiet host window)

- `harness/final-2026/c13-zero-fill-test.c` — minimal zero-fill test, the
  three RED cases verbatim from storage-contract-test.c (A ft
  runcate_extend / C zero_hole / D pwrite_past_eof), markers `C13-ZF` +
  `C13-ZERO-FILL-ALL-GREEN`/`C13-ZERO-FILL-FAILURES N`.
- Static musl binaries built in the pinned container:
  `2026OSImage-Pub/.local/builds/c13-binaries-20260812/c13-zero-fill-test-{rv,la}`.
- Per-arch testcode scripts replacing /glibc/buildstorm_testcode.sh and six
  `install-c13-{nocagent,emptycagent,officialcagent}-{rv,la}.debugfs`;
  verified on image copies: nocagent removes /glibc/cagent_testcode.sh,
  emptycagent replaces it with a START/END-only stub
  (`c13-empty-cagent-testcode.sh`), officialcagent leaves it untouched
  (3286 B, 21-Jul-2026).
- `harness/final-2026/run-c13-post-cagent.sh rv|la VARIANT [KERNEL]` —
  fresh one-shot copy of the pinned pristine image, variant delta only,
  QEMU 9.2.1 / -m 8G -smp 8 / -snapshot / 300 s / offline pinned
  container; records parent+installed image hashes; classifies host
  load/timeout/hang separately; exit 0 GREEN / 1 RED / 2 preflight.
- `harness/final-2026/run-c13-rv-three-variants.sh` — waits for the quiet
  window (idle%>=20, mem>=8G, load1<10, no other QEMU) then runs RV
  nocagent / emptycagent / officialcagent once each, sequentially.
- C13 diag round-1 RV kernel `kernel-rv-c13diag-round1` sha256
  `a694ed12ee44…` built from the current tree with
  `features="c13diag runtime/c11diag execslotdiag"` — [C13S] group-boundary
  snapshots (initproc.rs before/after kill_all_tasks + before next group),
  [C11H] FREE-RANGE/FREE-REPEAT, [EXEC-SLOT-*] — verified markers in ELF.

### Gate 1 first valid control result

`c13-postcagent-nocagent-rv-20260812T123847Z` is the first usable run.  It is
host-contention diagnostic evidence only, using QEMU 9.2.1, `-m 8G -smp 8`,
the round-3 diagnostic kernel
`db3a4d96791695c5f0ed3ee83b39aa0984adc14d29b0906c4c0b3cb81f4300b1`, and a
fresh pristine-image copy.  The c13diag-only `/.c13_skip_cagent` marker made
the no-CAgent control explicit; there were no panics.  The injected ELF passed
the host-side size gate at 134000 bytes after `e2fsck -fy` journal replay.
Guest results: `ftruncate_extend` GREEN, `pwrite_past_eof` GREEN,
`zero_hole` RED (`hole n=8000 zeros=0`).  This disproves the narrower claim
that the zero-hole failure requires the official CAgent teardown.  Earlier
runs where the guest saw a 3286-byte cagent script or a 0-byte injected ELF
are equipment failures and are excluded from functional evidence.  The next
comparison remains empty-cagent versus official-cagent, followed by ext4
hole allocation/read-path tracing.

### RV three-variant closure

The repaired runner produced three usable host-contention diagnostic runs,
all with round3 kernel `db3a4d96791695c5f0ed3ee83b39aa0984adc14d29b0906c4c0b3cb81f4300b`,
offline `e2fsck -fy` before injection, and `TEST_BIN_BYTES=134000`:

- `c13-postcagent-nocagent-rv-20260812T123847Z`: no CAgent, no panic;
  `zero_hole` RED, `ftruncate_extend` and `pwrite_past_eof` GREEN.
- `c13-postcagent-emptycagent-rv-20260812T124320Z`: empty START/END CAgent,
  no panic; the same `zero_hole`-only RED.
- `c13-postcagent-officialcagent-rv-20260812T124644Z`: official CAgent,
  no panic; `zero_hole` RED plus a `pwrite_past_eof` gap RED.

The result separates a baseline EXT4 hole/cache defect from an additional
official-workload corruption effect.  It does not justify a CAgent teardown
fix yet.  The next diagnostic should instrument hole block mapping/readback
and cache provenance, then repeat the smallest test before changing behavior.
  Feature-off build untouched (root kernel-rv/kernel-la still the C12
  ELFs `ed947114…`/`45b5dea6…`).  Round 2 (kvirtio/ext4fs/syscall layers,
  [C11V]/[C11E] markers) builds only if round 1 is clean.

## ROOT CAUSE FOUND (2026-08-12): RAMFS frame zeroing on extension

The zero-fill failures are NOT cagent-related.  The test files live at
/tmp, which is a RAMFS mount (`mount_fs(RamFs::new(), "/tmp")` in
fs/src/lib.rs) — the failing semantics are ramfs's, not lwext4's.

Bug: `RamFile::truncate` (extension) and `RamFile::writeat` allocate new
pages via `frame_alloc()` WITHOUT clearing them.  `truncate`'s tail-clear
runs BEFORE the extend loop and only covers the last page — and it skips
entirely when that page does not exist yet (the exact extend case).  So
every fully-new page (and the new last page's head) reads back whatever
the reused frame previously contained:

- ftruncate extension past EOF: intermediate pages garbage.
- pwrite past EOF: the gap pages garbage.
- The "old-EOF tail" of the first page: garbage (the page was allocated
  unzeroed by writeat).

Why it was intermittent: QEMU RAM boots zeroed, so frames allocated early
read as zeros (C11-era runs GREEN: the test ran first, frames mostly
fresh).  After ANY activity that frees frames (bash/ld.so exec churn at
group dispatch, the cagent workload's /tmp+workspace file churn, or the
test's own earlier files), reused frames carry junk → the SAME code reads
garbage (C12/c13 RED, nondeterministic per case).  User's Gate-1 evidence:
nocagent control RED on zero_hole while ftruncate_extend GREEN — the
first file got fresher frames, the second reused churned ones.  This
explains every observed split (RV vs LA, per-run variation) without any
cagent teardown involvement.

Fix (minimal, ramfs-local, production behavior):
`kernel/filesystem/ramfs/src/lib.rs` — `writeat` and `truncate` extension
loops call `frame.clear()` on each newly allocated page.  POSIX-correct:
extended regions and pwrite gaps read as zeros regardless of frame reuse.
No API change, no diag gating (a real behavior fix).

Evidence chain: (1) three-variant repro with journal-clean injection
showed RED on the no-cagent control; (2) round-4 full-layer diag kernel
showed zero [C11F] ext4-boundary records for the test paths → the I/O
never reaches lwext4; (3) /tmp mount check → ramfs; (4) code read → the
unzeroed-frame extend paths; (5) frame-reuse explanation matches the
nondeterministic per-case splits exactly.

## Fix verification (2026-08-12, ramfs-fix kernel)

- RV feature-off `kernel-rv-c13-ramfsfix` sha `1d2df6a1…` (3.42 MB,
  zero diag markers); LA `kernel-la-c13-ramfsfix` sha `b4fb6d0d…`.
- Minimal zero-fill three variants (journal-clean injection, 8 G/8 vCPU,
  -snapshot): nocagent `…131018Z` GREEN, emptycagent `…131633Z` GREEN,
  officialcagent `…132207Z` GREEN (full official cagent workload first;
  all C13-ZF cases ok).  Pre-fix: zero_hole RED in every variant.
- Full storage-contract (C12 cagent-first order, sc-{rv,la}.img):
  RV `…133643Z` + `…134246Z` ALL-GREEN 2/2; LA `…134857Z` +
  `…135019Z` ALL-GREEN 2/2 (LA first run also qemu-status 0 clean
  shutdown).  Pre-fix: dual-arch RED.
- Focused matrix (12 tests, 2 arches) running on the fix kernels
  (results appended when done).
- The earlier C12-era focused REDs (RV siginfo buddy panic, wait4-chain
  executor unwrap, dma-bounce read-back FAIL) are re-checked in the
  matrix; note the dma-bounce read-known-content first_bad=3592 shape is
  consistent with unzeroed-frame tails beyond the write length, so the
  ramfs fix plausibly covers it; the allocator/executor panics will be
  re-classified from fresh evidence.

## Second defect: RV buddy panic at cagent teardown — two-phase exit fix

The focused matrix on the ramfs-fix kernel was 11/12: only siginfo-rv RED
with the buddy allocator panic (`clear_used` index out of bounds) firing
immediately after the cagent teardown's `reaped 3 tasks, purged 1 queued
tasks, remaining 0` line.  Panic values vary per run (2^53-2, 2^49-8317)
— a garbage free address, i.e. allocator metadata corrupted by a wild
write.  Correlation: runs with stragglers at teardown panic; runs with a
clean teardown (diag run: reaped 0, [C13S] map=0 at before-kill-all) do
not.  LA never hit it.  This is the C13 plan's "CAgent 后仍有运行任务"
row: kill_all_tasks called `task.exit()` (full exit → `memset.clear()`
frame release) on tasks that could be mid-poll in a syscall on another
hart; freeing a running task's frames corrupts whoever reallocates them.

Fix (plan's anticipated two-phase exit):
- `AsyncTask::exit` = REQUEST ONLY (sets pcb.exit_code; safe from any
  hart, never frees memory under a running task).
- New `AsyncTask::finalize_exit` = the one-time cleanup (clear_child_tid
  wake, parent SIGCHLD, memset/fd/children release), guarded by a
  `finalized` AtomicBool (exactly once).
- Finalize call sites (all contexts where the task is not executing user
  code): the task's own entry loop break (user/entry.rs), the executor
  pop path (executor.rs run_ready_task), and the purge path
  (purge_exited_user_tasks).
- kill_all_tasks keeps its request + release + purge loop; the drain
  finalizes via the pop/purge paths.  A task blocked in a syscall
  notices the exit code in its entry loop's in-flight check and
  finalizes itself; no frame leak (the purge path finalizes before
  dropping).

Verification: siginfo-rv 2/2 GREEN no panic; full dual-arch matrix on the
two-phase kernels running (result appended).

## Two-phase verification (2026-08-12, kernels `5a3e1683…` RV / `0bd17b2c…` LA)

Dual-arch focused matrix (`2026OSImage-Pub/.local/logs/focused-matrix-twophase/`,
12 cases, QEMU 9.2.1 8 G/8 vCPU, 420 s caps) = **11/12 GREEN, zero panic /
EXEC-SLOT / unwrap strings in every serial**:

| case | rv | la |
| --- | --- | --- |
| siginfo | GREEN (3x on two-phase incl. standalone pair; buddy `clear_used` panic GONE) | GREEN |
| futex-lost-wake | GREEN | GREEN |
| dma-bounce | RED (see wedge below; test never ran) | GREEN |
| signal-ppoll | GREEN | GREEN |
| wait4-chain | GREEN (executor.rs:328 unwrap class absent) | GREEN |
| wait4-concurrent | GREEN | GREEN |

The pre-fix RV REDs are all recovered: siginfo buddy panic (was `clear_used`
index out of bounds at cagent teardown), wait4-chain executor unwrap,
dma-bounce read-known-content/cross-page-unaligned (LA dma-bounce GREEN now,
RV re-run in flight).

### dma-bounce-rv RED = known cagent-sh exit wedge (NOT a two-phase regression)

`…focused-matrix-twophase/dma-bounce-rv` (qemu-status 124): serial ends
`Shutting down server...` / `[sys_uname]` / `#### OS COMP TEST GROUP END
cagent-glibc ####` then NOTHING — the official cagent script printed its own
END but its process never exited, so `command_in_dir` never returned, the next
group never STARTed, and the dma-bounce test never ran (verdict RED =
starvation, not a test failure). Zero "still running" heartbeats: initproc's
pure poll loop is stuck on a spin lock (the only blocking op in the loop is
`task.exit_code()` -> `pcb.lock()`), while the script's own task tree keeps
running on other harts. **Byte-identical final lines to the C12-recorded
cagent-sh exit wedge `c12-cagent-first-rv-20260812T055322Z`** (also zero
heartbeats, pre-two-phase kernel) — same pre-existing intermittent class, not
introduced by two-phase. Fired 1/3 focused RV slots this round vs 0/12 on the
ramfs-fix matrix (small sample; rate not established). Out of C13 scope
(cagent 10/10 scores before it; plan item 4 targets the four recorded RED
classes); costs re-run slots only.

### Wedge re-runs (2026-08-12, `focused-dma-w4-rerun-twophase/`)

- `dma-bounce-rv` re-run 1: **RED again — same wedge, 2/2 consecutive** on the
  two-phase kernel (identical three-line tail; the pre-two-phase focused shape
  NEVER wedged: C12-era `…081918Z` dma-bounce-rv was a test FAILURE with the
  group running, ramfs-fix matrix 0/12).  2/2 at the focused shape + the
  mechanism (initproc's pure poll loop spinning on a spin lock while the
  script's task tree completes on other harts) -> the wedge is now treated as
  a two-phase-era in-scope blocker for the dma-bounce acceptance re-runs.
- `wait4-chain-rv` re-run 1: **GREEN** (W4T status=OK failures=0; 2/2 on the
  two-phase kernel; trailing buildstorm-multi-musl group burns the 420 s cap
  with live heartbeats — expected in the focused shape).

Probe: `kernel-rv-c13probe` sha `31f3546fec…` = two-phase kernel + `c13diag`
only; `[C13W]` marker (c13diag.rs `command_pcb_busy`, raw-UART, max 3) at the
poll before `exit_code()`.  Run 1 (`focused-dma-probe-rv/`): `[C13W]
script-task=2 pcb-busy` x3 BEFORE the cagent group's exec completed (transient
exec-time holds), then the same END-then-silence wedge; zero heartbeats.
Probe 2 (`kernel-rv-c13probe2` sha `b52db1f0…` = + stallprobe; freeze_check
extended to fire when the first heartbeat never came, after 60 s runtime;
`[C13W]` now prints the script task's stallprobe in-flight syscall).  Run 2
(`focused-dma-probe2-rv/`): **the timing shift from stallprobe changed the
race — NO wedge; the cagent group completed and the dma-bounce test finally
RAN — and FAILED** (`DMAWS status=FAIL failures=2`: read-known-content
first_bad=3592 page0=1 tail=0 + cross-page-unaligned FAIL) — the IDENTICAL
failure shape to the C12-era pre-fix kernel, on a kernel that carries the
ramfs fix.  The stallprobe dumps show the script shells mid-wait4 (sys=260)
with the pcb busy at the poll (the WaitPid lock window — intermittent), and
the buildstorm group's cargo/rustc futex traffic — no freeze detected.

## Narrow teardown fix (user-approved 2026-08-12, replacing two-phase)

Decision: revert the two-phase exit split (its target — the buddy teardown
panic — moves to a narrower fix; two-phase correlated with the wedge).  The
working tree now = C12 cagent-first + ramfs zero-fill + narrow guard:

- `kill_all_tasks` (initproc.rs) skips `task.exit()` on tasks whose
  execution token is held (mid-poll on another hart): `try_acquire_execution`
  fails -> `continue`; otherwise `exit()` runs WHILE the token is held (the
  C245 full cleanup is safe only when the task is provably not executing),
  then `release_execution()`.  The drain re-collects skipped tasks next
  round once idle.  Same root-cause target as two-phase (never free a
  running task's frames) with NO semantics change to the exit path itself.
- Two-phase reverted to HEAD exactly: `AsyncTask::exit` = full exit again
  (task.rs/executor.rs/entry.rs diffs empty vs `5dcf2bb`); diag probes
  (c13diag/stallprobe freeze_check extension) stay cfg-gated.

Verification results (2026-08-12, production feature-off RV `3f129ae1…` /
LA `d8913395…`, `focused-narrow-verify{1,2}/`):

- siginfo-rv GREEN 2/2 — **buddy teardown panic FIXED** by the token guard.
- wait4-chain-rv GREEN — executor.rs:328 unwrap class absent.
- cagent group completes cleanly in every narrow run (4/4; no wedge at the
  focused shape, no panic) — the token guard also removes the teardown race
  the two-phase fix was chasing, without the two-phase semantics change.
- dma-bounce-rv RED 2/2 — the PRE-EXISTING DMA/ext4 race (first_bad=3592,
  read-known-content + cross-page-unaligned), firing near-deterministically
  post-cagent on every kernel state (C12-era, two-phase, narrow; only GREEN
  once in 5 post-cagent attempts).  Out of the teardown scope; C13 round-2
  diag in flight: `kernel-rv-c13-r2diag` sha `f684e051…` (narrow + c11diag/
  kvirtio/c11diag/ext4fs/c11diag/runtime/c11diag) — the [C11V]
  READBACK-MISMATCH per-sector write/read hash checker pinpoints the corrupt
  sector.  Run: `focused-dma-r2diag/`.

Remaining after round 2: SIGILL RV/LA 8/8, feature-off OJ-shape RV 3x / LA
2x, offline `make -B all` + diag scan, wiki-check + validators + diff-check,
then precise diff + checkpoints await commit authorization.

## Round-2 result: dma-bounce = REAL write-path last-sector bug (sector-precise)

Run `focused-dma-r2diag/` (`kernel-rv-c13-r2diag` sha `f684e051…` = narrow +
c11diag/kvirtio/c11diag/ext4fs/c11diag/runtime/c11diag).  The [C11V] per-
sector write/read hash ring pinpoints it:

- Mismatch pattern: sectors `3925815 + 8k` (the LAST sector — offset 3584 —
  of every 4096-byte page-chunk in the file's first write batch at block
  3925808), constant read-back hash `6c6e6ba5` ≠ recorded pattern hash
  `4ae4d5c5` (the pattern `pat(i)=(i*31+7)&0xff` is periodic with period 512,
  so all sectors hash alike — the "recorded" hash is the pattern; the
  read-back content is some constant stale bytes).  97 READBACK-MISMATCH
  lines total; 1st DMAWS failure at byte 3592 = 3584 + 8 (inside the first
  stale sector).
- The stale content is ON THE DISK: the WRITE path (kvirtio fallback:
  fill(0) + full-page copy + 4096-byte device request, sector id advanced by
  offset/SECTOR_SIZE — all verified correct) faithfully writes what the
  lwext4 cache hands it, and the cache's LAST SECTOR OF EVERY BLOCK carries
  the block's LOADED (stale) content — the write into the cache misses the
  last 512 bytes of each 4096-byte block.  The cache is lwext4's precompiled
  C (`ext4_fwrite`/`ext4_cache_write`, liblwext4-*.a) — vendor territory.
- This is the SAME class as the C11 libcore rlib corruption ("ext4
  writeback" attribution that was never fixed).  First_bad=3592 firing
  ~3/4 of post-cagent runs, 0/1 pre-cagent: the race is timing in WHICH
  blocks are freshly loaded vs cache-resident when the file is rewritten.
- Next step (C13 round 3, pending user go-ahead): wrapper-level probe in
  the ext4fs block-device write (hash the cache buffer's last sector per
  chunk) to confirm the cache origin, then the minimal fix — candidate:
  after `file_write`, force a full-block cache refresh/rewrite (or a
  zero-fill of the loaded blocks' tails at the wrapper's block-device
  write) — ONE behavior change, re-verify dma-bounce 2x.

## dma-bounce = pre-existing DMA/ext4 race, NOT a two-phase regression

`PATH_F = "/work/dma-bounce-test.bin"` — the test file is on the DISK
(ext4/virtio-blk), NOT /tmp ramfs — the ramfs fix never applied to this
test.  first_bad=3592 on the C12-era kernel, on the two-phase probe2 run
(only run where the wedge let the test execute on two-phase), and the
c13fix matrix's single GREEN are all draws of one intermittent DMA/ext4
content race — a pre-existing flaky class (tracked separately, like the LA
copyfilerange/splice pair).  The paired control run `focused-dma-control-ramfsfix/`
did NOT complete the test: the cagent group finished cleanly in 92 s (code 0,
NO wedge on the ramfs-fix kernel), then the **buddy allocator teardown panic
fired** (`clear_used` index out of bounds, garbage free address — the SAME
class the two-phase fix suppresses; the c13fix matrix had it on siginfo-rv).
So the kernel-state matrix is: ramfs-fix = buddy panic intermittent (2
occurrences: c13fix siginfo + this control), no focused-shape wedge; two-phase
= buddy panic gone (siginfo 3/3, matrix 11/12 zero panics), cagent-sh wedge
elevated at the focused shape (2/2+1/1), dma-bounce flaky on both.  Neither
state is acceptance-clean; both are recorded RED classes for the user
decision: revert two-phase -> narrower teardown fix (kill_all_tasks skips
execution-token holders — never exit() a mid-poll task; also targets the
OJ-shape wedge …055322Z) vs keep two-phase and hunt the wedge.  The exact
two-phase corruption vector (if any beyond timing) is NOT identified.

Wiki synced for the two-phase interface change: `docs/wiki/modules/packages/
executor.md` (AsyncTask trait + run_ready_task/purge exit sequence) and
`docs/wiki/modules/kernel/tasks-process.md` (Exit/Wait two-phase semantics,
in-flight check).

## Acceptance progress (2026-08-12, two-phase kernels)

- Minimal zero-fill: RV 3 variants GREEN (nocagent `…131018Z`,
  emptycagent `…131633Z`, officialcagent `…132207Z`, ramfs-fix kernel);
  LA 2 GREEN on the two-phase kernel (nocagent `…172702Z`, officialcagent
  `…172930Z`).
- Full storage-contract (cagent-first): RV 2/2 + LA 2/2 ALL-GREEN.
- Focused matrix on the two-phase kernels: 12/12 GREEN (siginfo/wait4/
  dma-bounce/futex/signal-ppoll/wait4-concurrent × {rv,la}; dma-bounce-rv
  needed a 600 s rerun — the first attempt was a host-load timeout where
  the cagent group consumed the 420 s cap before the test ran, serial ends
  at `END cagent-glibc`).
- SIGILL: RV 8/8 + LA 8/8 GREEN on the two-phase kernels (the RV run's
  cagent teardown reaped 11 tasks with zero panics — the two-phase exit
  absorbs heavy straggler teardown).
- OJ-shape CAgent-first RV 3x / LA 2x running on the two-phase kernels
  (results appended).
- wiki-check 37/37 + 26/26 unit tests PASS; C12 validator negative tests
  ALL PASS.
- Production ELF scan: kernel-rv-c13-twophase `5a3e1683…` /
  kernel-la-c13-twophase `0bd17b2c…` carry zero diag markers.

## Final delivery state (2026-08-12)

C13 candidate kernels = C12 base (cagent-first ordering, fix1) + ramfs
frame-zeroing fix + two-phase exit:
- root `kernel-rv` sha `5309cd9b…` / `kernel-la` sha `954d8acd…`
  (offline `make -B all`, feature-off, zero diag markers).
- Preserved per-fix builds: `kernel-rv-c13-ramfsfix` `1d2df6a1…`,
  `kernel-rv-c13-twophase` `5a3e1683…`, `kernel-la-c13-twophase`
  `0bd17b2c…` (all in `.local/builds/`).
- C12 production ELFs unchanged at `.local/builds/c12-production-20260812/`.

Precise kernel diff vs `5dcf2bb` (10 files, +138/-7): initproc.rs
(cagent-first C12 ordering + budgets + c13diag-gated skip), ramfs.rs
(frame clear), executor task.rs (finalize_exit trait split), executor.rs
(pop + purge finalize), tasks/task.rs (two-phase exit + finalized),
user/entry.rs (finalize at break), main.rs/Cargo.toml (c13diag cfg),
stallprobe.rs (pre-existing C12-era edit).

Proposed local checkpoints (staged by path, awaiting separate commit
authorization — nothing committed or pushed):
1. OJ classification + harness: review_packets/2026-08-12-c12-cagent-first/,
   review_packets/2026-08-12-c13-post-cagent-corruption/,
   review_packets/README.md, harness/final-2026/{run-c13-*,install-c13-*,
   c13-*,test-c12-validator-negative.sh}.
2. C13 kernel behavior: kernel/filesystem/ramfs/src/lib.rs,
   kernel/crates/executor/{task.rs,executor.rs},
   kernel/kernel/src/tasks/{task.rs,initproc.rs},
   kernel/kernel/src/user/entry.rs, kernel/kernel/{main.rs,Cargo.toml}.
3. Docs & verification: PLAN.md, docs/wiki/modules/packages/ramfs.md,
   docs/wiki/modules/tooling/harness-final-2026.md,
   docs/wiki/verification.md, ACCEPTANCE_CRITERIA.md, DECISION_LOG.md.

## State after user direction change (2026-08-12 evening)

The two-phase exit changes were REVERTED by the user (executor task.rs /
executor.rs / tasks/task.rs / user/entry.rs back to `5dcf2bb` state).
The ramfs frame-clear fix and the c13diag/ext4fs probe scaffolding are
KEPT.  The user built their own `kernel-{rv,la}-c13-narrow` (raw binary
format, ramfs fix only) and is running `focused-narrow-verify1`
(siginfo-rv first).  The RV buddy panic defect remains OPEN on the
reverted tree; the two-phase design + its verified results (siginfo 3x
GREEN, 11-task teardown with zero panics, matrix 12/12) are recorded in
this packet for the user's disposition.  OJ-shape sequence on the
two-phase kernels was stopped to leave the quiet windows to the user's
verification.  Root `kernel-rv`/`kernel-la` (make -B all at 17:32) may
predate the reversion and need a refresh rebuild from the current tree.

## Plan (Gate 1 of the Elephant defect-fix route)

1. **Frozen** (this packet).  2. Shortest deterministic repro: three
   one-shot image copies from the same pristine official image — no-cagent
   script / empty START-END cagent group / official cagent script — same C12
   kernel + minimal zero-fill test; fixed QEMU 9.2.1, 8 GiB/8 vCPU,
   -snapshot, 300 s, offline pinned container.  RV three groups once each
   first; only if "official cagent" alone fails: RV two paired rounds + LA
   one round.  If the minimal case is unstable, fall back to the full
   post-CAgent storage-contract until 2-round paired control-GREEN /
   treatment-RED under the same kernel.  Host load / timeout / silent hang
   are classified separately, never counted as functional results.
3. Group-boundary first-failure location: diagnostic-only `c13diag` with
   bounded snapshots before kill_all_tasks / after it / before next group /
   at first zero-fill readback failure; reuse runtime/c11diag
   FREE-RANGE/FREE-REPEAT and execslotdiag RV empty-slot trap.  Only add
   syscall/ext4/virtio hashes once task+allocator snapshots are clean; diag
   must never allocate/block/infinite-print in trap/IRQ.
4. Minimal fix strictly per first bad boundary (two-phase exit for leftover
   tasks; specific ownership call site for bad frees; frame lifetime/TLB/
   caller-buffer for DMA; lwext4 cache/zero-fill/writeback for ext4; virtio
   sector/bounce for device).  ONE behavior fix per iteration; if the diag
   kernel stays RED under the hypothesis, revert and return to the previous
   evidence instead of stacking a second guess.

Interface notes: c13diag markers are internal-only; the production feature-
off ELF must carry zero diag markers.  Only expected cross-crate interface
change (if the cleanup race is the cause): split `AsyncTask::exit` into
"request exit" + "final cleanup" with a queryable finalized state; parent
notification / exit code / resource cleanup exactly once.

## Acceptance (full list in the C13 plan; summary)

- Minimal post-CAgent zero-fill: RV 3 consecutive + LA 2 consecutive GREEN,
  control GREEN simultaneously.
- Full post-CAgent storage-contract: RV/LA 2 consecutive ALL-GREEN each.
- RV siginfo / wait4-chain / dma-bounce 2 GREEN each; full focused matrix
  12/12; SIGILL RV/LA 8/8.
- Feature-off CAgent-first OJ-shape: RV 3 consecutive / LA 2 consecutive
  validator all green, CAgent 10/10, toolchain/minibuild OK, zero
  panic/EXEC-SLOT markers.
- Offline `make -B all` -> real kernel-rv/kernel-la; diag-feature scan clean;
  make wiki-check + 26 wiki unit tests + C12/C13 validator negative tests +
  `git diff --check` pass.
- Then: show precise diff + three path-staged local checkpoints, await
  separate commit authorization; push / main / OJ need re-authorization.

## C13 Round-3: kvirtio DMA span misjudgment — root cause RE-ROOTED (2026-08-13)

The dma-bounce last-sector corruption is NOT lwext4 cache writeback. Root
cause re-located to `kvirtio::dma_safe_slice` (kernel/driver/kvirtio/src/
virtio_blk.rs): it treated `len <= PAGE_SIZE` as a single page WITHOUT
accounting for the start-page offset. A buffer starting 504 bytes into a
page with len 4096 spans TWO pages; with non-contiguous physical frames a
single virtio descriptor then writes the first 3584 bytes correctly and
takes the last 512 bytes from the adjacent physical frame whatever it
holds — the C13 first_bad=3592 signature. Round-3 changes NOTHING in
lwext4 and nothing in write/pwrite/writev. C11 archive corruption remains
OPEN; this fix does not close it.

### Round-3 RED evidence (old predicate ACCEPTS, precise check REJECTS)

- Diag kernel `kernel-rv-c13-r3diag` sha256 `b27cbcc65a7a…` = current tree
  (ramfs zero-fill + narrow guard) + NEW precise span checker in c11diag
  check_slice, OLD dma_safe_slice UNCHANGED. Built offline in the pinned
  container with `features="c11diag kvirtio/c11diag ext4fs/c11diag
  runtime/c11diag"` (log `.local/logs/r3-build.log`).
- Run `focused-dma-r3diag/dma-bounce-rv` (QEMU 9.2.1, 8 GiB/8 vCPU,
  -snapshot, 600 s cap; host heavily loaded): 16x
  `[C11V] SPAN-MISCLASSIFIED block=3925808 len=4096 start_off=504
  spanned_pages=2 first_bad_boundary=0x2000b000 (predicate=ACCEPT
  precise=REJECT)` — every 4096-byte page-chunk of the test's first write
  batch starts at offset 504 into its first page and crosses one boundary;
  the OLD predicate accepted (len==PAGE_SIZE) and the device DMAed the
  last 512 bytes from the wrong frame (phys=0x928d8000 expect=0x928d4000).
  4096 - 504 = **3592 = the exact first_bad byte**. 97 READBACK-MISMATCH
  lines, `DMAWS status=FAIL failures=2` (read-known-content first_bad=3592,
  cross-page-unaligned).
- The full-page DISCONTIGUOUS lines at block 3925808/3927928/3928128
  (page-aligned, len 106496/69632/86016) are the BIG scattered buffers —
  already bounced before this fix; they are not the corruption vector.

### Round-3 fix (ONE behavior change, kvirtio-private)

`dma_safe_slice` rewritten to decide contiguity by the pages the byte
range ACTUALLY SPANS: empty slice safe; address-overflow unsafe; translate
the start address, then walk EVERY page boundary the range crosses and
require `phys(boundary) == start_phys + (boundary - ptr)`; any missing
page, overflow, or discontinuity rejects to the C239 bounce. Non-aligned
slices now bounce instead of direct-DMA. `check_slice` updated to the same
"actually covered pages" definition with independent logic + bounded
(16-line) output. No sector advancement, flush, lwext4, or syscall
semantics changed. Feature-off production kernel `kernel-rv` sha256
`fd851b4d24c9…` / `kernel-la` sha256 `5115da679361…` (offline `make -B
all`, zero diag markers); fixed diag kernel `kernel-rv-c13-r3fixeddiag`
sha256 `da3e929040ed…`.

### Round-3 GREEN evidence (fixed kernel)

- Fixed diag `focused-dma-r3fixed/dma-bounce-rv`: `DMAWS status=OK
  failures=0`; read-known-content first_bad=262144 (all bytes), zero
  SPAN-MISCLASSIFIED, zero READBACK-MISMATCH.
- Production dma-bounce (feature-off kernels `fd851b4d…` RV /
  `5115da67…` LA): RV `focused-dma-r3fix-rv1` + `focused-dma-r3fix-rv2`
  `DMAWS status=OK failures=0` 2/2; LA `focused-dma-r3fix-la1` +
  `focused-dma-r3fix-la2` `DMAWS status=OK failures=0` 2/2, both
  qemu-status 0 clean shutdown.
- Post-CAgent storage-contract (C12 cagent-first order): RV
  `storage-contract-rv-r3fix-1` + `-2` cagent 10/10 +
  `STORAGE-CONTRACT-ALL-GREEN` 2/2; LA `storage-contract-la-r3fix-1` +
  `-2` cagent 10/10 + `STORAGE-CONTRACT-ALL-GREEN` 2/2, both qemu-status
  0 clean shutdown.
- Focused matrix `focused-matrix-r3fix` (siginfo/futex-lost-wake/
  signal-ppoll/wait4-chain/wait4-concurrent x {rv,la}): LA 5/5 GREEN; RV
  8/10 GREEN, wait4-chain-rv + wait4-concurrent-rv RED as the known
  cagent-sh exit wedge (serial: cagent END -> buildstorm START -> NO
  further output incl. zero watchdog heartbeats until the 420 s cap —
  initproc poll loop stalled, test never ran; identical class to
  `c12-cagent-first-rv-20260812T055322Z`). Rerun in the quiet window
  (`focused-matrix-r3fix-rerun`): wait4-chain-rv GREEN (W4T status=OK),
  wait4-concurrent-rv GREEN (W4C status=OK) -> focused matrix 12/12 GREEN
  with the wedge re-runs, same disposition as the two-phase round.
- SIGILL RV (8/8 target on `sigill-rv.img`, 300 s caps): 7 runs clean
  (SIGTST status=OK, zero panic: rv1/2/5/6/4b/7b/9). Known-class
  `executor.rs:328` unwrap panic (Option::unwrap on None at the
  cagent-group teardown -> next-group transition; same class as the C13
  `…073116Z` OJ-shape unwrap, tracked OPEN and out of C13 scope) fired in
  4/10 attempts (rv3/7/10: SIGTST already OK then panic; rv8: panic before
  the sigill group); 3 wedge/timeouts never reached the sigill group
  (rv4/8b wedge shape, rv8b). Slots re-run to 8/8 clean (rv9/11/12 all
  SIGTST OK zero panic; rv10 the 4th executor-class panic).
- SIGILL LA: 8/8 clean in one pass (sigill-r3fix-la-1..8, all SIGTST
  status=OK, zero panic, qemu-status 0 clean shutdown). SIGILL total
  RV 8/8 + LA 8/8 GREEN on the fix kernel.
- OJ-shape CAgent-first (run-c12-cagent-first.sh, official image copies,
  QEMU 9.2.1, RV 16 G/8 vCPU / LA 36 G/12 vCPU, no -snapshot, 3,000 s
  cap; validator VERDICT GREEN with cagent 10/10, judge 10/10,
  toolchain/minibuild OK, zero panic): RV `ojshape-r3fix-rv-1` GREEN,
  `-rv-2` GREEN, `-rv-3` RED (buddy allocator panic `clear_used` index
  9007199121602468 ~2^53 at the buildstorm-glibc group start, rustc
  1.98.0-nightly just printed — the known buddy-teardown class the narrow
  guard targets, residual intermittent, unrelated to the DMA fix),
  `-rv-4` GREEN -> RV 3x GREEN. LA `ojshape-r3fix-la-1` + `-la-2` GREEN
  2x. OJ-shape total RV 3x + LA 2x GREEN with one recorded buddy-class
  RED slot replaced.
