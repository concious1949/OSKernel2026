# C11 — libcore rlib 完整性与存储契约闭环

Created 2026-08-10. Replaces the stale "ext4fs global-lock fix verified past the
corruption point" conclusion in PLAN.md. C11 is the only next task in PLAN.md.

## Evidence correction (2026-08-10)

| Run (log dir under `.local/official-assets/b5ec6ef8/logs/`) | Kernel sha256 | qemu-status | Serial evidence |
| --- | --- | --- | --- |
| Run #3 `final-rv-20260809T215247Z` (2026-08-09 21:52Z, 3,000 s) | `ef0c364a133f…` (freeze kernel) | **124** | `LLVM error: st_name (0xffffffff) is past the end of the string table of size 0x385b` at `libcore-ec6d73671a804765.rlib`; `could not compile core` |
| Run #5 `final-rv-20260810T051408Z` (2026-08-10 05:14Z, 3,000 s) | `b1c79c3778d9…` (EXT4_GLOBAL kernel) | **124** | NO archive error in serial; compile progressed past run #3's point — but the run is a TIME-RED (host signal at 3,000 s). **A pass of one corruption point in an uncompleted run does not prove the fix.** |
| 12:53Z final `final-rv-20260810T125354Z` (2026-08-10 12:53Z, 3,000 s) | `ef0eb930207d…` (final candidate) | **124** | `LLVM error: st_name (0xfffff000) is past the end of the string table of size 0x2320` at the same rlib; `could not compile core` |

Full serial logs remain in place under `official-assets/b5ec6ef8/logs/`; the
packet `evidence/` holds run-metadata, qemu-status, validator output, judge
JSON, serial keylines, and serial sha256 for each of the three runs, plus the
frozen source manifest.

### Reclassification

- `ef0eb930207d…` (RV) / `b979c64c2e1…` (LA), built 2026-08-10 11:30 from the
  frozen C9+C10 tree + EINTR entry fix + EXT4_GLOBAL (`build-final-eintr2-20260810.log`):
  **focused 12/12 baseline (matrix `logs/focused-matrix-final-eintr2-20260810`),
  but OJ REJECTED** — the OJ reported the libcore rlib `st_name` archive error
  again (user record; no OJ result page is kept locally). Functionally RED for
  BuildStorm COMPILE.
- Run #5's claim "VERIFIED: compile passed run #3's corruption point with no
  archive error" is **retracted**. Run #5 is evidence that the corruption point
  varies between runs (table size 0x385b vs 0x2320, st_name 0xffffffff vs
  0xfffff000) — a content-corruption-under-reader signature, not a fixed-offset
  fault.
- `EXT4_GLOBAL` (kernel/filesystem/ext4fs/src/lib.rs:34) is **retained** in the
  tree (still the only defense against concurrent lwext4 entry points racing
  the shared block cache), but the "fixed libcore corruption" attribution is
  removed. It was never proven to fix the archive damage; run #5 only proves it
  did not obviously break the compile.

## C11 task (per user choice: single candidate = first-boundary root cause + storage contract)

1. **Short repro**: disposable copy of the official RV image with ONLY the
   guest group script replaced (skip minibuild; keep official `rm
   target/$AXTGT`, tg-xtask prebuild, and the verbatim `cargo xtask arceos
   build` command). At most one 2,400 s + one 3,000 s diagnostic run, QEMU
   9.2.1, 8 GiB, 8 vCPU, `-snapshot`; start only with load1 < 10 and no other
   QEMU.
2. **Behavior-invariant diagnostic kernel** (probes do NOT enter the
   candidate): bounded file-op recording for the `--crate-name core` process
   (temp file / rename relationships, write/pwrite/writev input hashes,
   mmap/ftruncate/fsync/msync calls, virtio commit and read-back hashes); per
   DMA slice, check ALL cross-page physical mappings ("first/last look
   contiguous but middle page not" cases); buddy alloc/dealloc range,
   alignment, used-bit, free-list adjacency assertions.
3. **First inconsistent boundary decides root cause**: DMA misjudgment ->
   full per-page continuity check; bounce before/after mismatch -> copy/
   lifetime; device read-back mismatch -> block commit/flush; device correct
   but file read wrong -> lwext4 mapping/cache; LLVM-side -> toolchain.
4. **C11 candidate** (single): the proven first causal fix + storage contract:
   ftruncate sparse extension (inode size grow + zero the exposed tail of the
   old EOF block; shrink keeps existing logic); legal seek past EOF
   (SEEK_SET/CUR/END; negative results EINVAL); pwrite negative/overflow
   validation, write at specified offset, zero-fill gaps, no shared-offset
   mutation; ext4_fwrite past EOF allocates at the target logical block;
   ext4 inode/filesystem flush + fsync/fdatasync + full-mount sync;
   `BlkDriver::flush()` (internal, no ABI change) + kvirtio
   VIRTIO_BLK_F_FLUSH; FileAreaMeta original mapping end (MAP_SHARED last page
   writes back only the requested range, no page-boundary file growth); msync
   range validation + shared-page writeback + backend flush, unknown/conflicting
   flags rejected (no fake success); C239 DMA safety -> per-page physical
   continuity with chunked bounce fallback retained. NO parked-thread
   experiment, heap growth, perf tuning, or resident probes.
5. **Gate outcome**: the dual-architecture storage-contract target group
   passed once per architecture. RV's following group hit the known executor
   panic; RV short-core was PROGRESS-GREEN/TIME-RED, not a completed pass.
   The feature-off source was frozen by the 177-file C11 manifest, published
   as `c3c8c4da` after an authorized audit, and submitted to the OJ by the
   operator on 2026-08-11. The official 3,000-second RV/LA/CAgent matrix is
   still open; any qemu-status 124, missing marker, or archive error remains
   RED. No automatic OJ retry is authorized.

## Frozen source fingerprint

`evidence/kernel-source-manifest.sha256` — sha256 of every file under
`kernel/` (excl. `target/`, `mount.img`), sorted; aggregate tree hash
`cbb972dc2a47c00c93426bc704610e0f06c37ca4ca269f1ce04e3cb0cd2192d3` (the tree
that built `ef0eb930…` / `b979c64c…`; no source file was modified after the
11:30 build — newest source mtimes 10:59-11:00, `.cargo/config.toml` and
`mount.img` are container artifacts).

## Diagnostic kernel (C11-2, feature `c11diag`, NEVER in the candidate)

Built from the frozen tree with `features="c11diag kvirtio/c11diag
ext4fs/c11diag runtime/c11diag"`. All probes are behavior-invariant
(no I/O-path locks, no allocation, rate-bounded polyhal `println!`).

- **Layer 1 — virtio (driver/kvirtio/src/virtio_blk.rs)**: per-DMA-slice
  per-page physical continuity walk with the "first/last contiguous but
  middle page gap" case that `dma_safe_slice` (first/last bytes only) would
  wrongly accept; full-buffer commit hash at write commit and re-hash after
  completion (WRITE-BUF-MUTATED); 65,536-entry sector map (write hash per
  512-B sector, compared on every read-back → READBACK-MISMATCH = device
  delivered ≠ written bytes).
- **Layer 2 — FS (filesystem/ext4fs/src/lib.rs)**: full-range
  write/read/truncate records + read-back comparison for libcore/rlib paths
  only; exact-match compare (path, offset, len) → READBACK-MISMATCH = app
  reads back ≠ app wrote at the FS boundary (cache/mapping corruption),
  while a clean FS boundary exonerates the stack below and points at
  archive-bytes/toolchain.
- **Layer 3 — syscall (kernel/src/diag.rs + syscall/{fd,mm,task}.rs)**:
  exec tag for argv `--crate-name core`; tagged-process bounded records of
  write/pwrite/writev/read (offset+len+hash), open/rename/unlink (path
  hashes), ftruncate, fsync, msync, mmap.
- **Layer 4 — allocator (crates/runtime/src/heap.rs)**: exact range +
  alignment checks on alloc/free, sampled outstanding-alloc ring for
  double-free/foreign-free.
- **Layer 5 — guest script** (harness/final-2026/c11-repro-testcode.sh):
  official buildstorm script minus minibuild; official `rm target/$AXTGT`,
  tg-xtask prebuild, and verbatim `cargo xtask arceos build` kept. Injected
  into a disposable official RV image copy (e2fsck -fy + debugfs,
  install-c11-repro.debugfs; image `c11-repro-rv.img` sha
  `1243704a29d8d2ab…` ≠ official `d74e4365…`, /glibc/buildstorm_testcode.sh
  verified 0755).

First inconsistent boundary decides the root cause (decision tree in the
C11 task section): DMA misjudgment → per-page fix; bounce before/after
mismatch → copy/lifetime; device read-back mismatch → block commit/flush;
FS boundary clean + archive error → lwext4 mapping/cache or toolchain.

Runner: `harness/final-2026/run-c11-repro-rv.sh [2400|3000]` — host-gated
(load1 < 10, no other QEMU), pinned container + QEMU 9.2.1 + 8 GiB +
8 vCPU + -snapshot, evidence dir with serial/qemu-status/metadata/load log.

## Diag-kernel build state (2026-08-10)

- Diag RV kernel `kernel-rv-c11diag-bcb5b36f51ad` (sha256
  `bcb5b36f51ad…`) built in the pinned container with
  `features="c11diag kvirtio/c11diag ext4fs/c11diag runtime/c11diag"`
  (log `.local/logs/build-c11diag-rv.log`); earlier builds
  `-fd4481c959db` / `-25b52089d1ef` superseded by the heap-noise fix.
- Smoke 1 (150 s, `c11-smoke-20260810T160235Z`): boot + group start + exec
  tag GREEN; FREE-FOREIGN flood from the sampled alloc ring (ring cycling)
  → replaced by an exact hash-slot double-free check (alloc clears the
  freed mark; collisions only cause missed detections).
- Smoke 3b (90 s, `c11-smoke3b-20260810T161453Z`): ZERO allocator-noise
  lines; group start reached; probes quiet when nothing is wrong (the
  virtio/FS layers print anomalies only, by design).

## C11-3 contract fixes (implemented 2026-08-10, compile-checked RV+LA)

- Kernel: lseek negative result -> EINVAL (fs/src/file.rs); pwrite
  negative/overflow validation (fd.rs); `BlkDriver::flush()` +
  `VirtIOBlock::flush` (VIRTIO_BLK_T_FLUSH) + `KernelDevOp::flush` (was
  todo!()) + `Ext4FileWrapper::flush` (cache + device flush) + real
  `sys_fsync`/`sys_sync` (no fake success); `FileAreaMeta.file_end` +
  bounded `write_page`/Drop writeback (no page-boundary file growth) +
  eager-fill zero tail; `sys_msync` (range/flag validation EINVAL,
  MS_INVALIDATE/unknown rejected, shared-page writeback, backend flush);
  C239 `dma_safe_slice` per-page physical continuity (bounce fallback kept).
- Vendor lwext4 (checksums refreshed for ext4.c + file.rs): ftruncate
  extension grows the inode size and zeroes the old-EOF block tail (shrink
  unchanged); ext4_fwrite past EOF extends to the target offset first so
  blocks allocate at the target logical block (gap stays a hole); fread
  fpos>=fsize guard; fseek relaxes to legal past-EOF offsets, negative
  results EINVAL, SEEK_END sign fixed; Rust file_seek clamp removed.
- Storage-contract test (harness/final-2026/storage-contract-test.c,
  testcode scripts, install-*.debugfs, dual-arch musl binaries in
  focused-binaries-20260809): ftruncate extend/shrink/re-extend, zero
  holes, pwrite past EOF + offset preservation + negative/overflow errors,
  lseek past EOF + EINVAL, non-page-aligned MAP_SHARED msync visibility +
  no page growth, msync flag validation. Deterministic RED on the frozen
  kernel, GREEN target on C11.

## First diagnostic run — c11-diag-2400-20260810T164706Z (2026-08-10)

Kernel `kernel-rv-c11diag-bcb5b36f51ad`, disposable repro image, official
QEMU shape, 2,400 s. Host preflight (PSI/CPU-idle/MemAvailable — the
diagnostic gate is now separate from the official quiet window):
psi_cpu_some10=0.89 idle%=42.1 mem=93.7G.

**Functional RED reproduced at guest ~1,240 s**: `st_name (0xffffffff) is
past the end of the string table of size 0x2320` at the SAME
libcore-ec6d73671a804765.rlib corruption point as the 12:53Z final
(0xfffff000@0x2320; run #3 was 0xffffffff@0x385b). Table size 0x2320 is
deterministic (archive layout); the st_name garbage value varies between
runs (0xfffff000 vs 0xffffffff) = stale/uninitialized content, not a
deterministic offset misplacement.

**Boundary census (the first-boundary decision tree):**
- FIRST-LAST-CONTIG-BUT-MIDDLE-GAP: 0 — `dma_safe_slice` NEVER accepted a
  discontinuous slice (all 8,490 DISCONTIGUOUS write slices went through the
  safe bounce/chunk path). DMA misjudgment EXONERATED.
- WRITE-BUF-MUTATED: 0. Bounce copy/lifetime EXONERATED.
- Virtio READBACK-MISMATCH: 0 (best-effort sector map; the rlib reads were
  served from the lwext4 cache, so no device read-back occurred for them).
- FS-level READBACK-MISMATCH: 0 — but the FS write side was BLIND: rustc
  writes the archive under a temp name (filtered by the `.rlib`-only path
  filter) and reads it back under the final name; 218 sequential 4K reads
  (o=0x0..0xd9000) recorded on the final path, ZERO write records.
- Heap anomalies: 0.
- C11K tagged-process layer: DEAD this run — `--crate-name core` is two
  argv entries (`--crate-name`, `core`); the contains("--crate-name core")
  tag never matched (all exec tags a=0x0).

**Conclusion**: the corruption is delivered by FS reads at the archive
tail (string/symbol table); the DMA/device layers are clean at every
instrumented boundary. Root cause is ABOVE the device — FS-level (write
placement/offset handling, lwext4 cache) or toolchain-side. The C11-3
contract fixes (ftruncate extension, seek-clamp removal, target-block
allocation, flush) target the FS-level suspects.

**Probe fixes for the follow-up** (built as `kernel-rv-c11diag2-…`):
exec tag matches split argv (windows(2)); FS layer-2 filter covers temp
names (`path.contains(".rlib")`); FS ring 4096 -> 16384 (read-back compare
survives longer write sequences). A follow-up 2,400 s run needs explicit
authorization (the one-run cap was reached; no auto rerun).

## Diag run 2 — c11-diag-2400-20260810T174310Z (full 2,400 s window, qemu-status 124)

Kernel `kernel-rv-c11diag2-420f5f398f9a` (split-argv exec tag, temp-name FS
filter, 16k FS ring). st_name did NOT fire in this window (serial st_name
count 0). Findings:
- Archive writes STRICTLY SEQUENTIAL — offset/clamp handling EXONERATED.
- Three IDENTICAL 43,277-byte write chunks observed — write-content anomaly
  UNRESOLVED (same bytes written three times; source unknown).
- 465 READBACK-MISMATCH records judged LIKELY sector-map collision artifacts
  (best-effort 65,536-entry map), not device corruption.

## Diag run 3 — c11-diag-2400-20260810T183412Z (ABORTED)

Kernel `kernel-rv-c11diag3-c25cdeb5564f`. ABORTED per operator direction at
guest ~240 s during the tg-xtask arceos build step (no qemu-status file;
serial cut mid-build). No further attribution runs; goal switched to shipping
an OJ candidate. The cargo "out of range integral type conversion" message in
this window is the known 1970-clock artifact, not a new fault.

## Production candidate (C11-3 built + FROZEN 2026-08-10)

Feature-off production kernels built with `make -B all` (offline, 0 errors,
real ELFs, 256 MiB heap, zero probe strings; log
`2026OSImage-Pub/.local/logs/build-c11-production-20260810.log`):
- RV `5528790d9de92f69e26793e61bd51c34b08de5e772791dac4e35f68da3352608`
- LA `e30044996f1c9566642c8d6191930a0251bd4ea31f3f45c9f4ab5fd7ecef5111`

Gates on the frozen kernels (all logs under
`2026OSImage-Pub/.local/logs/`):
- storage-contract dual-arch 1x each, target group ALL-GREEN:
  - RV `storage-contract-rv-20260810T190112Z` — qemu-status 0,
    `STORAGE-CONTRACT-ALL-GREEN`, group buildstorm exited code 0 in 14 s.
    NOT a clean shutdown: the NEXT group (buildstorm-multi-musl) immediately
    triggered the KNOWN executor panic `current_task()` unwrap None at
    executor.rs:293 (tracked todo, pre-existing).
  - LA `storage-contract-la-20260810T190640Z` — qemu-status 0, ALL-GREEN,
    group buildstorm exited code 0 in 17 s; the following splice-musl group
    completed code 0 normally (no executor panic in this window).
- RV production short-core `c11-diag-2400-20260810T190735Z`: PROGRESS-GREEN /
  TIME-RED — qemu-status **124**, NO completion marker (buildstorm-glibc still
  running at guest 2,177 s; host 2,400 s timeout killed QEMU). st_name count
  0: the compile passed EVERY prior corruption point incl. the 12:53Z-final
  death line, with no archive error and no panic. This is NOT a PASS — it is
  an uncompleted run that passed all prior failure points.

Source frozen: `evidence/kernel-source-manifest-c11.sha256` (177 files, tree
hash `3c05b83d0016b7f7ba9c…`); handoff doc
`official-assets/b5ec6ef8/macos-git-handoff-c11-20260810.md`. The earlier
C11-2 manifest (`kernel-source-manifest.sha256`, tree `cbb972dc2a…`) built
the OJ-rejected `ef0eb930…`/`b979c64c…` pair and is superseded.

## Status

OJ TRIAL SUBMITTED (2026-08-11) — NOT final acceptance. GitLab `main` and the
submitted OJ revision are
`c3c8c4da758d05fde9700f8e7bd1db7f97651372` (kernel tree `767ad4ce`). The
remote SHA was read back equal after an ordinary non-force push.

First diagnostic run reproduced the functional RED and exonerated DMA/device;
diag2 found sequential writes plus an unresolved repeated 43,277-byte payload;
diag3 was aborted per operator direction. The C11 production candidate remains
frozen with storage-contract target-group GREEN once per architecture (RV was
followed by the known executor panic in the next group) and RV short-core
PROGRESS-GREEN/TIME-RED without a completion marker.

The OJ result is pending and there is no automatic retry. `st_name` recurrence
returns the task to archive first-boundary diagnostics; BuildStorm COMPILE plus
CAgent success makes C11 an OJ-GREEN candidate; any different first failure gets
its own focused packet. Official 3,000-second RV/LA1/LA2, CAgent 10/10,
stability repeats, and physical-board evidence still block FINAL acceptance.

Operationally, sirgroup is now the sole source/Git/build authority. Mac receives
a One Way Safe source backup and no longer commits or pushes. See
`../../REMOTE_EXECUTION.md`; this update supersedes the original task section's
future-tense macOS publication instructions without altering its historical
diagnostic record.
