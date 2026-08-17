# OJ Readiness - C16 RC1 (main-branch release candidate)

Updated 2026-08-17 UTC.

This file is a publication checkpoint, not a declaration of final
acceptance.  C16 RC1 publishes the C15 BuildStorm checkpoint `e572f6c`
plus the C16 fs compatibility fixes (writable-directory EISDIR + empty
pathname ENOENT).

## Current status (C16 RC1 candidate, 2026-08-17)

- **LA GREEN ×2**: official-shape runs `c16-la1-fixed2-…` and
  `c16-la2-fixed2-…` (unmodified official image, pinned contest
  container, QEMU 9.2.1, 3,000 s outer limit) — CAgent 10/10,
  toolchain/minibuild ok, `BUILDSTORM_COMPILE mode=multi ok=true`
  (1225.02 s / 1221.98 s, bytes=1714568), natural shutdown
  ("Shutting down..." after the last group), BuildStorm judge
  180/180, validator PASS.
- C16b fixes behind the LA green: `File::async_write` no longer
  propagates a stat failure (vfscore default stat = EPERM) — a
  stat-less fd (cargo/tokio's eventfd wake, 8-byte write) had its
  write fail EPERM, breaking tokio and ultimately rustc's
  `output.write(&bytes).is_ok()` assertion (attribution corrected from
  the C15 root-directory reading — an empty `PathBuf` also renders as
  "/" and `ft=None` marks stat failure, not a directory); shutdown now
  prints the marker via `println!` (log max level defaults to OFF).
- **RV official-shape verdict: TIME-RED (allowed item)** —
  `c16-rv2-fixed2-20260817T140432Z` (kernel `66ec7305…`, 8G/8/
  -snapshot, QEMU 9.2.1, pinned container, 3,000 s outer limit):
  CAgent 10/10, toolchain 8/8 + minibuild 12/12, BuildStorm
  compiled 23 crates then STALLED at `ax-posix-api` (~1,000 s of
  zero compile output) until the 3,000 s outer kill (qemu-status
  124, no shutdown marker — expected on timeout).  Zero
  panic/abort/EXEC-SLOT lines.  The stall-at-ax-posix-api class is
  the open item for a future campaign; LA crosses the same crate
  and finishes ~1,222 s.  Run 1 (`c16-rv1-fixed2-…122431Z`) was
  interrupted by host TERM at 2,054 s and carries no verdict.
- No OJ submission was made for C16; this is the release push.

## Production Outputs (C16 RC1 candidate)

| Architecture | SHA256 |
| --- | --- |
| RISC-V64 `kernel-rv` | `66ec7305f79e4f6c3fd015b15fb504ec2bdd65052afadad9652aee142b037d2a` |
| LoongArch64 `kernel-la` | `49e4d370ef20c961a6f58b58fbdbc85528a7d78ed735eeb40b8f39335b11d78a` |

Both are real feature-off ELF files built offline with `make -B all`
(the 256 MiB production heap), zero stallprobe/execslotdiag diagnostic
strings; clean-export reproducibility re-verified before publication.

## C16 verification summary

- Pre-fix RED dual-arch (fd-root-open FAILURES=5) → post-fix GREEN
  dual-arch (FAILURES=0) on QEMU 9.2.1.
- fs unit tests 11/11 in the pinned container.
- Regression: write-bounce OK, storage-contract ALL-GREEN, ext4-lock
  PASS — dual-arch each; no panic/abort/data error.
- wiki 37/37 + 26 tests; analyzer 7/7; `git diff --check` clean.
- Detail: `review_packets/2026-08-17-c16-rc1/README.md`.

## Historical: C11 OJ trial (ACCEPTED, 40 pts)

- Commit `c3c8c4da758d05fde9700f8e7bd1db7f97651372` (kernel tree
  `767ad4cebf517b21e56190e4993ff7d8200bc27d`), submitted 2026-08-11,
  user-reported ACCEPTED 2026-08-12 (40 pts, toolchain/minibuild
  baseline only; CAgent NOT REACHED).  Production kernels then:
  RV `5528790d9de9…` / LA `e30044996f1c…`.
- Raw outputs: `2026OSImage-Pub/.local/oj/c11-20260812/`; classification:
  `review_packets/2026-08-12-c12-cagent-first/`.

## Final Acceptance Still Open

- Official OJ confirmation of BuildStorm COMPILE `ok=true` on both
  architectures (RV 3,000 s completion is the known open item).
- CAgent 10/10 confirmed on the OJ platform after a future submission.
- Required stability repeats and physical-board gates (VisionFive 2 /
  2K1000LA when the organizers release the hardware cases).
- QEMU success is not physical-hardware acceptance.

The preliminary `31db380` / `1849.97` result remains historical only.
Live gate status is maintained in `PLAN.md`.
