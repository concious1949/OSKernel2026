# PLAN — OSKernel 2026 Final

Updated 2026-08-17 (C16 RC1 candidate: LA official-shape GREEN ×2 —
CAgent 10/10, toolchain/minibuild ok, `BUILDSTORM_COMPILE ok=true`
(1225 s / 1222 s), natural shutdown marker, validator PASS.  RV
official-shape VERDICT IN — `c16-rv2-fixed2-20260817T140432Z`:
CAgent 10/10, toolchain/minibuild ok, 23 crates compiled then
STALL at `ax-posix-api` (~1000 s silent → 3,000 s outer kill,
qemu-status 124, zero panics) — TIME-RED, the one allowed red item;
Gate 6 CLOSED.  Candidate kernels RV `66ec7305…` / LA `49e4d370…`.
No final acceptance claimed; RV BuildStorm completion within
3,000 s stays the open item (stall-at-ax-posix-api class).  Packet
`review_packets/2026-08-17-c16-rc1/`).

## C16 — fs compatibility fixes (2026-08-17, released in RC1)

Mechanism (C15 round-2 capture): the LA rustc abort's failing write was
`write-err pid=421 fd=22 err=EPERM flags_bits=0x80002 path=/` — a file
opened at "/" O_RDWR; the kernel's `open("/", O_RDWR)` SUCCEEDED (Linux:
EISDIR), so the errant write failed LATE inside rustc's
`output.write(&bytes).is_ok()` assertion instead of at open time.

- `File::from_resolved` (fs/src/file.rs): directory + O_WRONLY/O_RDWR →
  EISDIR at open time (read-only dir opens stay allowed); access mode +
  file type read once; regular-file O_TRUNC unchanged.
- `sys_openat`: empty pathname → ENOENT before resolution (PathBuf root
  representation untouched).
- runtime/src/heap.rs: `irq_save/restore` cfg fixed to riscv64 (+ x86_64
  host no-op) so `cargo test -p fs --lib` compiles on x86_64 (previously
  `cfg(not(loongarch64))` emitted RISC-V asm on x86_64).  Host test
  caveat: NEVER set `--cfg root_fs="ext4"` — lwext4_rust's `no_mangle
  malloc` hijacks glibc malloc → infinite recursion SIGSEGV.
- Gates: pre-fix RED dual-arch FAILURES=5 (fdroot-red-…070708/070709Z) →
  fs unit tests 11/11 in the pinned container → post-fix GREEN
  FAILURES=0 dual-arch (…100647Z); write-bounce OK failures=0 dual-arch;
  storage-contract ALL-GREEN dual-arch; ext4-lock PASS dual-arch; clean
  export `make -B all` twice → RV `ff1ffc90…` / LA `9b83d8fb…`
  identical; zero stallprobe/execslotdiag strings; wiki 37/37 + 26
  tests; analyzer 7/7.
- **Gate 6 LA GREEN after C16b (2026-08-17 evening)**: the pre-fix
  official-shape runs (`c16-la1-…102710Z`, `c16-la2-…`) reproduced the
  rustc stdout-abort at a compiler_builtins compile END (~338-340 s).
  **Attribution corrected from the C15 reading**: `write-err … fd=22/24
  err=EPERM count=8 ctx=write:async ft=None flags_bits=0x80002 path=/`
  is NOT a root-directory open — `PathBuf::path()` renders an empty
  PathBuf as "/", and `ft=None` means `File::file_type()` failed
  (vfscore's default `stat` is EPERM).  fd-table dump
  (`c16-la-fddump1-…`) shows the failing fd as the process's ONLY
  stat-less fd among Device/File/Fifo entries = a socketpair/eventfd/
  epoll fd (cargo/tokio's eventfd wake, 8-byte write).  Mechanism:
  `File::async_write` ran `self.file_type()?`, propagating the default
  EPERM before the non-regular writeat path.  **Fix**: stat failure is
  treated as non-regular-file (falls through to writeat; SocketPair/
  EventFd implement it).  Also `shutdown()` now prints "Shutting
  down..." via `println!` (the log crate's max level defaults to OFF,
  so the validator's shutdown marker never appeared).  Verified:
  `c16-la1-fixed2-…` + `c16-la2-fixed2-…` both
  `BUILDSTORM_COMPILE ok=true` (1225.02 s / 1221.98 s,
  bytes=1714568), judge 8+12+40+120 = 180/180, CAgent 10/10,
  `Shutting down...` after the last group, validator PASS.

## C15 — BuildStorm campaign (2026-08-16/17, checkpoint `e572f6c`)

Packet `review_packets/2026-08-16-buildstorm-e572f6c/`.  Delta vs the
436.2-evaluated `503cd7b`: C14b memset fix + write-bounce.

- **FREEZE class RESOLVED**: focused timed-build freeze = write-path
  user-page fault re-entering EXT4_GLOBAL on the same hart; sys_write/
  writev/pwrite bounce the user buffer (≤64 pages) BEFORE VFS.  Focused
  timed-build COMPLETED (`BUILDSTORM_COMPILE mode=multi ok=true`, 312 s)
  — campaign's first ok=true; LA OJ-shape compiled 41 crates.
- **LA rustc stdout-abort class** (timing-dependent; identity CAPTURED
  in round-2): root-directory fd written via O_RDWR — the C16 fix above
  closes the divergence (open fails EISDIR at open time).
- **RV OJ-shape**: timeout/slow class (2 runs zero faults).  The
  `executor.rs:328` empty-slot panic in `…182906Z` was PROBE
  SELF-TRIGGERED (freeze probe called current_task() from the timer
  IRQ); the production empty-slot panic remains unobserved.
- Byte-identity re-baselined: ANY source-line addition shifts
  panic-location constants → byte-identity across diagnostic edits
  UNACHIEVABLE; anchors RV `c67b9cae…` / LA `b292d76c…` were the C15
  round-2 tree (C16 supersedes).

## C11 OJ verdict (2026-08-12, user-reported)

C11 (`c3c8c4da`, production RV `5528790d9de9…` / LA `e30044996f1c…`,
feature-off, 256 MiB heap) was **ACCEPTED, score 40** (toolchain/
minibuild baseline only; CAgent NOT REACHED).  Raw outputs under
`2026OSImage-Pub/.local/oj/c11-20260812/`.

## Closed campaigns (verdict lines; detail lives in their packets)

- C12 CAgent-first: RV fix1 (IllegalInstruction stval→sepc) +
  CAgent-first GROUP_ORDER; PROVEN dual-arch 10/10 before BuildStorm.
  Packet `2026-08-12-c12-cagent-first/`.
- C13 post-CAgent corruption (CLOSED 2026-08-13): ramfs zero-fill +
  teardown guard + kvirtio span — GREEN.  Packet
  `2026-08-12-c13-post-cagent-corruption/`.
- C14 archive first-boundary (CLOSED 2026-08-14): reached the archive
  boundary, the 3,000 s cap cut the read-back — TIME-RED /
  attribution-insufficient.  Packet `2026-08-13-c14-archive-boundary/`.
- C14b sort_rebuild scramble (CLOSED 2026-08-15/16): deterministic
  model replay; fix = ONE file (memset.rs) in `e572f6c`; RED→GREEN
  dual-arch + ladder GREEN.  Packet
  `2026-08-15-la-ojshape-sortrebuild-scramble/`.

## Gate dashboard

- Active candidate: C16 RC1 on `main` (this release).  Default heap 256
  MiB; probes feature-gated off in the production kernels; 4 memory fixes
  kept (C10c buddy, IRQ-safe heap, segmented MemSet + spine + chunk
  fallback, MemArea 64 B, quarantine reservation, freeram fix, O_APPEND
  fix, write-bounce).
- Storage contract: dual-arch ALL-GREEN (C11 pair + C13 + C15 + C16
  post-fix).  LA pre-existing: copyfilerange-musl + splice-musl FAIL
  (byte-identical across kernels) — tracked LA1/LA2.
- BuildStorm official: still 0/3 COMPILE on the OJ (the focused and
  official-shape `ok=true` evidence is local; the OJ run's ok=true is
  the gate).  RV 3,000 s completion stays the known red item for C16 —
  both C16 RV official-shape runs stalled at `ax-posix-api` after 23
  crates (≥1000 s silent, killed by the 3,000 s outer limit); LA
  crosses the same crate and finishes ~1222 s.
- Post-C11 executor-slot: fix1 SIGILL-misroute fixed; the RV `…182906Z`
  empty-slot panic RE-CLASSIFIED as probe self-trigger (2026-08-17) —
  the production class remains OPEN, unobserved.
- OJ submissions: C10 REJECTED (libcore rlib `st_name` archive error);
  C11 `c3c8c4da` ACCEPTED/40.  No automatic resubmit; OJ-shape runs are
  diagnostic-class, never official.

## Execution boundary

- Sirgroup is the sole source-edit/Git/build endpoint (external gitdir
  `/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git`);
  old Mutagen sessions retired; One Way Safe sirgroup→Mac backup only;
  mypc / cslab read-only archives.  Checkpoint on `dev/*`; `main` =
  judged candidates.  Trusted builds/QEMU only from the canonical
  sirgroup dir with the pinned offline contest container (manifest
  `8d501be5…`, config `60e9bfa0…`), QEMU 9.2.1 (submission reference),
  official images, and the exact 3,000-second official limit.  No
  unapproved push, OJ retry, destructive cleanup, or performance trade
  against correctness.

## Retained accepted baseline

C188 writeback offset; C192 LA FPU retry; C198 no cross-thread
force-unlock; C224 O_TRUNC/allocator/hlt/validator; C225 atomic
same-mount EXT4 rename; C239 contiguous virtio DMA bounce; C240 default
user SIGILL terminates; C242 32-bit FUTEX_WAIT recheck; C248 direct-map
`virt_to_phys` + exited-task completion; C5 sys_ppoll/poll sigmask; C6
`tlb_epoch_bump` local-hart flush; C7 SA_SIGINFO a1 + rt_sigframe + mask
semantics.

## Layer B correctness closure

LA kernel-window refill; cross-hart stale-TLB epoch; COW local TLB
flush; frame quarantine; virtio read bounce; clone child-before-yield;
sbrk Mmap; exec sibling-thread exit; ext4 dir open real inode; default
SIGSEGV immediate exit.

## Completion definition

Pre-board completion requires trace-free BuildStorm LA1+LA2+RV within
the official limit, CAgent RV+LA 10/10, preliminary compatibility,
clean-export reproducibility, and board runbooks.  QEMU success is not
physical acceptance.  Fixed official inputs: source `b5ec6ef8497e…`
(tree `48bf203392ef…`), platform limit 3,000 s, baselines RV 1616.09 s /
LA 1985.21 s.
