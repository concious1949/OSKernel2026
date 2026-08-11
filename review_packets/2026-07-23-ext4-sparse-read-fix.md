# EXT4 Sparse Read Fix — Experiment Packet

**Date:** 2026-07-23
**Status:** Sparse fix required; readat and process-wait blockers under isolation

## 2026-07-24 01:26 KST diagnostic-ladder audit

- New durable evidence:
  `/home/yxzhang/oskernel-final-2026-codex/review_packets/buildstorm-la-diag-20260723-225552/`.
  It contains raw serial logs and preserved v5--v8 kernels.
- Diagnostic LKG control: rustup/rustc/cargo proxies fail with the original
  relocation error; direct nightly rustc succeeds, but direct nightly cargo
  times out.  This separates the cargo hang from the sparse corruption.
- v6/v7: rustup enters normal Rust code, prints its version, and panics in the
  `wait-timeout` crate while querying rustc.  Rustc proxy returns 132 and cargo
  times out.  Enabling SXE/ASXE in v7 does not change the result, so LASX is
  not established as the root cause.
- v8: reverting the read path in a mixed candidate yields GLIBC symbol/version
  errors.  Because several version states differ, this is a regression signal,
  not proof that either readat implementation is correct.
- v5/v6 also expose a large-read/scheduler issue: rustup SHA256 can stall, and
  one run panics at `executor.rs:200` when `current_task()` unwraps a missing
  per-hart task.  The next readat comparison must hold every other source byte
  constant and explicitly reject this panic.
- `build-v9.log` is not evidence of a repository Makefile defect.  It runs
  Cargo without `ROOT_MANIFEST_DIR`; the kernel Makefile exports the variable.
  The next trusted build must use repository-root `make -B all`.
- Current source/checksum state is mixed.  Assemble a fresh isolated candidate
  instead of restoring or overwriting the dirty worktree in place.

## 2026-07-23 22:37 KST v5 audit

- The earlier C compile blocker is resolved.  Current local and `cslab`
  candidate hashes match:
  - `ext4.c`:
    `0dd53792c5c6e02e4d0d8a7f74379841bb707714bd5f35ddb7148a42a39755b9`
  - `ext4fs/src/lib.rs`:
    `c49bb624e275c87d9783582a18622e99768e8d5047bf1d016dec69dd54ba0d0f`
  - lwext4 checksum manifest:
    `676b32bcc8b6b8936a66ab84084f2b0e1fcec7f9938fb4c646903168f1992134`
- The preserved v5 ELF hashes are LA
  `6bad3253f22a60f8ed81ec0389a0763ac7dab1df8eb3e4eda80c1f79ec4a47b8`
  and RV
  `5229a3413e11388e152d46e9978279baf3d68ddf02a7d11004c7d5d4b0d7e045`.
- The v5 packet contains build logs, binaries, hashes, source patches, and a
  diagnostic summary, but no matching raw QEMU serial log or BuildStorm judge
  output.  The reported removal of the relocation failure and subsequent
  rustc/cargo behavior are diagnostic claims until repeated with the exact v5
  kernel and immutable transcript.
- TLS, futex, loader relocation, process exit, and userspace spin remain
  competing hypotheses.  No kernel behavior should be changed until a bounded
  focused run records the exact command, return status or timeout, last
  syscall, task state, and userspace PC.
- Official gate status is unchanged: BuildStorm red; v5 RV, CAgent, and
  runtime-matrix replay open.

## 2026-07-23 14:24 KST audit correction

- The current local and `cslab` `ext4.c` bytes match at SHA256
  `1c5cef734bafb9954b9d16f373aa3cb1c09656c075d046b8be56bbff5426bb00`.
- The current sparse-hole handler is followed by an extra `}` at line 1803.
  An isolated LoongArch lwext4 build in the offline contest image reaches the
  C compiler and fails with `label 'Finish' used but not defined`, followed by
  top-level parse errors at lines 1826--1850.  Therefore the present candidate
  has not produced an accepted kernel.
- The earlier Cargo “directory sources are not intended to be edited” failure
  is no longer the current `cslab` blocker: all vendor checksum manifests
  audit clean there, and offline locked `cargo metadata` exits 0.  The local
  lwext4 checksum manifest is still stale and must be updated after the source
  is finalized.
- `la-rustup.serial`/`la-verify.serial` show the 16.5 MB rustup read completing
  and logical blocks 328 and 3294 reading as zero.  This validates the expected
  data and the diagnostic oracle.  It is not promotion evidence for the
  current source because the exact source hash → kernel hash → QEMU transcript
  chain was not preserved, and the currently selected QEMU kernels are the
  CAgent LKG binaries.
- Planning progress remains 66%.  No BuildStorm gate has advanced.

Immediate sequence:

1. Remove only the stray brace and review the intended minimal sparse diff.
2. Update only required Cargo checksum metadata and re-audit the vendor tree.
3. Compile lwext4 for both targets before starting the full kernel build.
4. Run offline `make -B all`; preserve build log, source diff, source hash,
   fresh ELF hashes, and `file`/`readelf` output in one immutable evidence
   directory.
5. Reject the run if either kernel hash equals the CAgent LKG.
6. Run the exact fresh LA kernel through sparse contract, rustup SHA, rustc,
   cargo, minibuild, and unmodified official BuildStorm.
7. Repeat on RV, then replay dual-architecture CAgent and the 36/36 matrix.

## Changes Applied

### 1. `vendor/lwext4_rust-0.2.0/c/lwext4/src/ext4.c` — Sparse hole fix in `ext4_fread_no_lock`

**Root cause:** Two bugs in the aligned multi-block loop and final partial block
path of `ext4_fread_no_lock`:

**Bug 1 (aligned loop, lines 1767-1801):** When the inner coalescing loop
encountered a hole (`fblock == 0`), the `!fblock_start` guard at line 1778
conflated "uninitialized" and "previous was hole", setting `fblock_start = 0`.
The contiguity check `(fblock_start + fblock_count) != fblock` then failed to
break because `0 + 0 == 0`. The hole was counted in `fblock_count` (=1), and
the next real block's coalescing read placed physical data into the hole's
buffer position. This shifted data: the hole block contained garbage from the
next real block instead of zeros.

**Bug 2 (final partial block, lines 1803-1818):** `ext4_fs_get_inode_dblk_idx`
returns `fblock = 0` for a hole. Line 1809 computed `off = 0 * block_size = 0`
and read physical block 0, which contains filesystem metadata, instead of
zero-filling the hole.

**Fix:**
- Inner loop: added early break on `fblock == 0` (hole) before coalescing
- After inner loop: added `if (fblock == 0)` branch that counts consecutive
  holes with a look-ahead loop, then zero-fills them in one `memset`
- Added `if (fblock_count == 0)` guard when starting fresh after a hole to
  correctly initialize `fblock_start` and `fblock_count` to 1
- Final partial block: added `if (fblock != 0)` branch — reads bytes for real
  blocks, `memset(0)` for holes
- Preserved: unaligned first block, contiguous-block coalescing, fpos/rcnt/size
  accounting, EOF truncation, locking, and error semantics

### 2. `kernel/filesystem/ext4fs/src/lib.rs` — Reverted whole-file readat workaround

The experimental `readat` read the entire file into a temporary buffer to work
around an alleged fseek bug. `ext4_fseek` is a simple fpos setter (no I/O); the
real issue was sparse read corruption. Reverted to CAgent LKG form: fseek +
file_read. The stat identity and path_deal_with fixes are retained.

### 3. `tests/ext4/sparse_read_test.c` — NEW sparse read contract test

Static/no-libc test covering:
- Single large read across real→hole→real blocks
- Page-by-page read
- Non-zero seek into hole, read across into real block
- Unaligned read crossing hole boundary
- EOF read returns 0
- fpos tracking through holes (sequential reads)
- Tail partial hole (hole in last partial block)
- External file probe (optional, for official rustup verification)

### Files NOT changed (retain CAgent LKG state):
- `vendor/lwext4_rust-0.2.0/src/file.rs` — `file_inode_get()` and zero-read
  diagnostic retained
- `kernel/kernel/src/syscall/mm.rs` — experimental mmap changes NOT reverted
  in this pass (separate concern from sparse read)
- `kernel/kernel/src/user/mod.rs` — diagnostic changes NOT reverted
- `kernel/kernel/src/tasks/task.rs` — mmap counter NOT reverted

## Build and Test Plan (on cslab)

1. Sync source to cslab
2. `make -B all` in network-disabled contest container
3. Boot LA kernel with official image, QEMU 9.2.1, `-smp 8 -m 8G`
4. Run sparse_read_test_la
5. Run `sha256sum /root/.cargo/bin/rustup`
6. Run `rustc --version`, `cargo --version`
7. Run unmodified official BuildStorm script
8. Repeat on RV
9. Verify all four BuildStorm judges pass
10. Cumulative regression: CAgent 10/10, 36/36 matrix

## Acceptance Criteria

- [ ] sparse_read_test passes on LA and RV
- [ ] Official LA rustup SHA256 matches
  `09c3b7b029daeb4a51a2a39fc2330344baa11da71763b66ea72c0cae12a44240`
- [ ] BUILDSTORM_TOOLCHAIN ok on LA and RV
- [ ] BUILDSTORM_MINIBUILD ok on LA and RV
- [ ] BUILDSTORM_COMPILE mode=multi ok=true on LA and RV
- [ ] Build artifact >= 500000 bytes
- [ ] CAgent 10/10 on both architectures (no regression)
- [ ] 36/36 runtime matrix green
- [ ] No forbidden markers, ungated diagnostics remain gated
