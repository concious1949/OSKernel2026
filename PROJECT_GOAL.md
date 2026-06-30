# Project Goal

Status: complete for the 2026-06-30 initial submission window.

Final repository state:

- Final branch: `main`
- Highest-scoring judged kernel commit: `31db3800a5bc45446f5b7483195590b73a996a54`
- Score tag: `oj-1849-clone-burnerquar`
- Recorded OJ score: `1849.97`
- Commits after `31db380` are documentation/compliance cleanup only.

The final technical goal was to produce an OS kernel submission for the 2026 OS
kernel implementation track before the 2026-06-30 initial deadline that:

- Builds through `make all`.
- Produces the required `kernel-rv` and `kernel-la` ELF outputs.
- Runs in the official contest Docker/QEMU environment.
- Mounts the contest EXT4 test image, discovers test scripts, emits the required
  `#### OS COMP TEST GROUP START/END <name> ####` markers, and exits cleanly.
- Maintains an honest development history with AI usage disclosure, baseline
  attribution, source licensing, documentation licensing, and meaningful commit
  messages.

That goal has been met. The active summary is now `docs/PROJECT_BOOK.md`; the
active score record is `docs/oj-scores.csv`; final readiness is recorded in
`OJ-READY.md`.

## Historical Strategy

The project followed an incremental scoring strategy:

- Fork, not from scratch.
- Locked baseline: ByteOS commit `06171525001d73f8660c9fb23b11690b32cefe3d`.
- Primary language: Rust.
- Architecture target: RISC-V and LoongArch.
- Verification target: official contest image and OJ score results.

See `DECISION_LOG.md`, `review_packets/`, and `docs/PROJECT_BOOK.md` for the
durable decisions and final design summary.
