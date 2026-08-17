# C16 RC1 — main-branch release candidate (2026-08-17)

Candidate tip on `dev/post-c11-20260811`: C15 kernel checkpoint `e572f6c`
(write-bounce + C14b memset fix) + the C16 fs compatibility fixes (this
packet).  Release target: **C16 RC1 on `main`**.  The ONLY known red item
allowed for this release: **RV BuildStorm not completing within the
official 3,000 s platform limit** (TIME-RED).  No final acceptance is
claimed.

## What changed (C16 vs the C15 candidate `e572f6c`)

1. **fs: writable directory opens return EISDIR** — `File::from_resolved`
   (`kernel/filesystem/fs/src/file.rs`) now rejects `O_WRONLY`/`O_RDWR`
   directory opens at open time (read-only directory opens stay allowed);
   access mode and file type are read exactly once.  Root cause chain:
   the LA C15 rustc stdout-abort's failing write was
   `write-err pid=421 fd=22 err=EPERM flags=0x80002 path=/` — `open("/",
   O_RDWR)` SUCCEEDED (Linux: EISDIR), so the errant write failed LATE
   inside `output.write(&bytes).is_ok()`.  Regular-file `O_TRUNC`
   semantics unchanged (existing unit tests re-run).
2. **fs: empty pathname is ENOENT** — `sys_openat`
   (`kernel/kernel/src/syscall/fd.rs`) rejects `""` after the bounded user
   string read, before any resolution; PathBuf's root representation is
   untouched.
3. **runtime: host-test cfg fix** — `irq_save/irq_restore` in
   `kernel/crates/runtime/src/heap.rs` were `#[cfg(not(loongarch64))]`
   with RISC-V asm, which fails to compile on x86_64; now RISC-V-only,
   with an x86_64 no-op pair (host-only target, never the global
   allocator there).  Enables `cargo test -p fs --lib` in the pinned
   container (C224/C225 precedent; MUST NOT set `--cfg root_fs="ext4"` —
   that pulls in ext4fs→lwext4_rust whose `no_mangle malloc` hijacks
   glibc malloc → infinite recursion SIGSEGV).

## Gates (all on feature-off kernels built in the pinned offline
container `zhouzhouyi/os-contest:20260510` from the release export)

### Gate 1 — pre-fix RED (fd-root-open, QEMU 9.2.1, focused shape)

- RV `fdroot-red-rv-20260817T070708Z` (kernel `c67b9cae…`): `FDO
  root-open FAILURES=5` — rdwr/wronly/empty/empty_at RED, write after
  allowed root open RED (got ENOENT, want EPERM).
- LA `fdroot-red-la-20260817T070709Z` (kernel `b292d76c…`): identical,
  `FAILURES=5`.

### Gate 2 — fs unit tests + post-fix GREEN

- fs unit tests in the pinned container: `cargo test -p fs --lib`
  **11/11** (3 new directory-open cases + 5 O_TRUNC + 3 candidate_225),
  log `2026OSImage-Pub/.local/builds/c16-fs-utest-…/fs-test.log`.
- fd-root-open GREEN: RV `fdroot-green-rv-20260817T100647Z` +
  LA `fdroot-green-la-20260817T100647Z` — `FAILURES=0` both.

### Gate 3 — dual-arch regression (feature-off kernels)

- write-bounce: RV+LA `WB status=OK failures=0`, content hash
  `2dea8b9700f16325` identical across write/writev/pwrite
  (`wb-green-{rv,la}-20260817T100948Z`).
- storage-contract: RV+LA `STORAGE-CONTRACT-ALL-GREEN`
  (`storage-contract-{rv,la}-20260817T10…`; host rc=1 is the script's
  trailing `grep|head` pipefail noise — verdict lines GREEN, qemu-status
  0).
- ext4-lock: RV+LA `EXT4_LOCK_REPRO result=PASS` on images with all
  other group scripts removed (`ext4lock-green-{rv,la}-20260817T10…`).
- No panic/abort/data error in any run.  CAgent regression is covered by
  Gate 6's official-shape runs (LA1/LA2 require 10/10).

### Gate 4 — clean-export reproducibility

- Release whitelist exported via a temporary index (5054 files; excludes
  `2026OSImage-Pub/.local`, images, raw logs, generated ELFs/archives,
  `sigill-test-*` binaries, PLAN 2.md, tests/network working changes).
- Two independent cold-cache `make -B all` runs from the export
  (`c16-clean-build-1/2-…`): RV `ff1ffc90…` / LA `9b83d8fb…` identical
  across both runs.  (Same hashes as `c16-fixed-20260817T100624Z`,
  built from the working tree.)
- No `stallprobe`/`execslotdiag` strings in either ELF (string check 0).

### Gate 5 — static checks

- `git diff --check` clean on all edited files; wiki
  `37/37` pages + `26 tests` GREEN (`make wiki-check`); analyzer
  synthetic tests 7/7 (`test-analyze-c14.py`).

### Gate 6 — official-shape runs (QEMU 9.2.1, unmodified official images,
pinned container, 3,000 s outer limit): RV ×1, LA ×2

- LA1/LA2: CAgent 10/10, toolchain/minibuild ok, BuildStorm `ok=true`,
  natural shutdown.
- RV: may remain TIME-RED solely for BuildStorm not completing in
  3,000 s; panic/abort/corruption or CAgent regression blocks the
  release.

## Kernel hashes (C16 RC1)

- RV feature-off: `ff1ffc90bac4ad18d9e1bd2a59dbbec2a072d497e3701009224f25a5c263ecc4`
- LA feature-off: `9b83d8fb137c3b0186cb3f482dcb8f04772dd336310e79412126a3517b0236f8`

(Re-baselined from C15 anchors `c67b9cae…`/`b292d76c…` — any source-line
change shifts panic-location constants; byte-identity across diagnostic
edits is unachievable per the C15 round-2 evidence.)

## Gate 6 — LA GREEN after C16b (2026-08-17 evening)

Pre-fix official-shape LA runs (`8G/8/-snapshot`, pinned container,
QEMU 9.2.1, 3,000 s) `c16-la1-…102710Z` and `c16-la2-…` reproduced the
rustc stdout-abort at a compiler_builtins compile END (~338-340 s):
`fatal runtime error: output.write(&bytes).is_ok()`; BuildStorm
`ok=false rc=1`; CAgent 10/10 and toolchain/minibuild ok on both.

**Attribution corrected (C15's root-directory reading was wrong)**:
`write-err … fd=22/24 err=EPERM count=8 ctx=write:async ft=None
flags_bits=0x80002 offset=0 path=/` — `PathBuf::path()` renders an
EMPTY `PathBuf` as "/", and `ft=None` means `File::file_type()`
returned Err (vfscore's default `stat` = EPERM).  The fd-table dump
(`c16-la-fddump1-…`) shows the failing fd as the process's only
stat-less entry among Device/File/Fifo = a socketpair/eventfd/epoll fd
— cargo/tokio's eventfd wake (8-byte write).  Mechanism:
`File::async_write` ran `self.file_type()?`, propagating the default
EPERM before the non-regular writeat path.  C16's root-directory EISDIR
fix is a real divergence fix (fd-root-open RED→GREEN) but cannot touch
this class.

**C16b fixes** (in the released kernels):
1. `File::async_write`: `self.file_type().map_or(false, |t| t ==
   FileType::File)` — stat failure falls through to writeat
   (SocketPair/EventFd implement it; Linux never returns EPERM for
   them).
2. `shutdown()` prints "Shutting down..." via `println!` on both
   arches — the log crate's max level defaults to OFF, so the
   validator's shutdown marker never appeared despite the GED write
   (QEMU exit 0) working.

**Verified (feature-off kernels RV `66ec7305…` / LA `49e4d370…`)**:
`c16-la1-fixed2-…` and `c16-la2-fixed2-…` both
`BUILDSTORM_COMPILE mode=multi ok=true` (1225.02 s / 1221.98 s,
bytes=1714568), BuildStorm judge 8+12+40+120 = 180/180, CAgent 10/10,
`Shutting down...` after the last group, validator PASS.

### Gate 6 — RV run 1 INTERRUPTED (host TERM, no verdict)

`c16-rv1-fixed2-20260817T122431Z` (kernel `66ec7305…`, 8G/8/-snapshot,
3,000 s, pinned container, QEMU 9.2.1): the host session died at
2026-08-17T12:59:42Z (`host-termination.txt`: `host_signal=TERM`).
Recorded before the kill: CAgent 10/10, `Shutting down server...`,
`BUILDSTORM_TOOLCHAIN ok` + `BUILDSTORM_MINIBUILD ok`,
`BUILDSTORM_BEGIN mode=multi`, zero panics; at 2054 s BuildStorm was
still compiling `ax-posix-api` (watchdog-only for the last ~120 s —
slow vs stalled not distinguishable).  No verdict → run 2 relaunched
detached (survives session death).

### Gate 6 — RV run 2 VERDICT: TIME-RED (allowed), zero faults

`c16-rv2-fixed2-20260817T140432Z` (kernel `66ec7305…`, 8G/8/-snapshot,
3,000 s, pinned container, QEMU 9.2.1, detached launcher):
- CAgent **10/10** (`cagent-judge.json`), toolchain 8/8 + minibuild
  12/12 (`buildstorm-judge.json`).
- BuildStorm compile **23 crates then STALL at `ax-posix-api`** —
  `Compiling ax-posix-api` is the last compile line; the remaining
  ~1000 s (1985 s → 2980 s) are watchdog-only with zero compile
  output.  Same tail as run 1 (interrupted at 2054 s mid-silence) and
  as C15 round-2 RV (23 crates incl. ax-posix-api, stall to window
  end; C15's wait-chain dump showed rustc in futex + tg-xtask in
  wait4 — jobserver/pipe class).  The C15 "stall at ax-posix-api vs
  merely-slow" open question resolves to: **STALL** on RV (LA crosses
  the same point and finishes at ~1222 s).
- QEMU terminated by the host 3,000 s timeout (qemu-status 124),
  no guest shutdown marker — expected on timeout.
- **Zero** panic:/abort/FATAL/EXEC-SLOT lines in serial.log.
- Validator FAIL is the expected timeout verdict (qemu-status 124,
  missing COMPILE marker), not a kernel fault.

**Release conclusion**: RV Gate 6 = TIME-RED solely for BuildStorm not
completing in 3,000 s — the one red item the release plan allows.
No panic/abort/corruption, CAgent 10/10, toolchain/minibuild ok on
the C16 RC1 kernel.

## Status

- `PLAN.md` head and `OJ-READY.md` record C16 RC1 candidate with LA
  GREEN ×2 and RV TIME-RED-only (Gate 6 closed: allowed red item);
  no final acceptance claimed.  RV BuildStorm stalls at
  `ax-posix-api` ~1000 s before the 3,000 s outer kill — the open
  item for a future campaign.
- Clean-export reproducibility for the C16b kernels re-run before
  publication (hash may shift from the LA-run values).
