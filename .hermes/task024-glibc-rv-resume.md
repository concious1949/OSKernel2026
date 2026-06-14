# TASK-024 (RESUME, focused) — glibc dynamic loader on RISC-V

## ROOT CAUSE (CONFIRMED by Claude — do not re-investigate from scratch)
RV-glibc programs die with: `libm.so.6: version GLIBC_PRIVATE not found (required by libm.so.6)`.
The loader-trace from the prior 024 run shows MIXED glibc version nodes resolved in one process
(GLIBC_2.27 / 2.28 / 2.33 / 2.34 / GLIBC_PRIVATE) — i.e. `libm.so.6` and `libc.so.6` are resolved
from DIFFERENT glibc builds (test-bundled `./lib` vs system `/glibc/lib`), and GLIBC_PRIVATE is
per-build-private, so the version mismatch is fatal. This ONE root cause kills the ENTIRE glibc-RV
column (basic/busybox/lua/libcbench = 0) + glibc perf (netperf/iperf GLIBC_PRIVATE) + glibc LTP
(exit-139 segfault storms). musl is healthy = the baseline to preserve.

## Resume point
Prior WIP (parked, rescue `af1080b`) added a per-rootfs default in
`kernel/kernel/src/tasks/stack.rs`: `LD_LIBRARY_PATH=/glibc/lib:./lib` for `/glibc` programs
(`/musl/lib:./lib` for `/musl`). RIGHT DIRECTION, never verified to acceptance. Resume from there.

## First gate (small, measurable — STOP and report here)
Official image (`zhouzhouyi/os-contest:20260510`, `--network none`, `nightly-2025-01-18`):
- `make -B all` -> ELF `kernel-rv`/`kernel-la`.
- RV-glibc basic: 32 cases run + pass (START/END + each `Testing <case>`), NO exit-139, NO
  GLIBC_PRIVATE error. Target: RV-glibc basic 0 -> full.
- basic-4 NON-REGRESSION: rv+la x glibc+musl basic ALL still pass (musl MUST NOT regress).

## Approach
1. Reproduce on a judge-like rv image; for a failing glibc binary, print which FILE each `.so`
   resolves from (libc, libm, libpthread, interpreter ld-linux-riscv64-lp64d.so.1) — confirm the
   cross-directory version mix.
2. Make glibc resolution SINGLE-SOURCE: every glibc `.so` (incl. the interpreter) from ONE
   consistent glibc set. Either fix LD_LIBRARY_PATH order so bundled `./lib` (which matches the
   binary) wins consistently, OR make `/glibc/lib` the single coherent set so `./lib` cannot shadow
   it with a mismatched version. NEVER mix in `/musl`.
3. Verify GLIBC_PRIVATE now resolves (no version error) and the program runs.

## Constraints
- Do NOT touch the LTP scoring/runner path (initproc LTP counting) — keep the honest LTP numbers.
- Do NOT touch the cancel/signal/futex-exit family (crashed RV basic before, 712->289).
- Additive only: musl MUST NOT regress. WIP -> `wip/TASK-024`; main ONLY after basic-4 passes.
- ltp always last; staged sdcard masters read-only (copy to /tmp); never weaken harness/fake output.

## Acceptance
- basic-4 pass AND RV-glibc basic 0 -> full; evidence: official-image command + per-arch basic
  output + a root-cause/fix writeup in `review_packets/2026-06-14-TASK-024-glibc-rv.md`.
- On pass: commit, push `wip/TASK-024` (Mac pushes — remote has no GitLab creds), report basic-4
  evidence + RV-glibc delta. Do NOT write OJ-READY (stacks toward a later >1296 submission; not
  submittable alone).
- Repair-loop budget: 2 failures on the same error class -> STOP, write the cluster to
  `.hermes/PARKED-FOR-CLAUDE.md`, report. Do not third-try the same approach.
