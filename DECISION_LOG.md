# Decision Log

Record durable project decisions here. Do not use this for routine task logs.

## Decisions

### DECISION-001: Baseline and Language

Status: DECIDED 2026-06-08 (by Claude, per PROJECT_GOAL baseline-selection ownership)

Decision:
Fork the Starry / starry-next family — an ArceOS-based, componentized monolithic
kernel. Primary language: Rust.

- Primary fork target: `oscomp/starry-next` — the recognized 2025 oscomp
  competition base; ships ready-made `make oscomp_run ARCH=riscv64|loongarch64`.
  Note: archived 2025-11-26 (no longer maintained upstream).
- Upgrade/alt source: `Starry-OS/StarryOS` — actively maintained successor,
  Apache-2.0, Rust 94.6%, 647+ commits. Adopt instead if M0 shows equal or better
  out-of-box pass rate and clean oscomp wiring.
- Strong backup baseline: `Byte-OS/ByteOS` — flat-arch kernel with PolyHAL
  cross-architecture HAL, native riscv64 + loongarch64. Use if Starry's
  out-of-box pass rate disappoints in M0.

Why:
- Native dual-arch (riscv64 + loongarch64) is the scarcest capability and a hard
  contest requirement; ArceOS axhal provides it first-class.
- Rust + component architecture is the most agent-friendly to hand between
  Codex/Hermes — compile-time safety catches the error classes agents hit most.
- starry-next is the official oscomp base → cleanest baseline attribution and a
  defensible "incremental contribution" story for judging/compliance.
- Largest ecosystem: official tutorial book, training camp, videos, many public
  team forks → agents can extend syscalls by reading official docs.

Excluded:
- NPUcore-IMPACT: LoongArch-only + physical 2K1000 board track, not QEMU dual-arch.
- Phoenix / Titanix / NighthawkOS (past award winners): strong on RISC-V but
  LoongArch support unconfirmed/secondary; forking a finished winner also weakens
  the incremental-contribution narrative the contest grades.
- From scratch: infeasible to pass 12 test groups on two arches before 2026-06-30.

To confirm in M0 (on WSL, inside `zhouzhouyi/os-contest:20260510`):
- Clone `oscomp/starry-next`; run `make oscomp_run ARCH=riscv64` and
  `ARCH=loongarch64`; record which test groups pass out of the box.
- A/B the same against `Starry-OS/StarryOS` (timebox: half a day); pick by real
  pass count + both arches actually booting. Lock the exact upstream commit hash.
- Confirm the license file (ArceOS lineage is GPL-3.0 / Apache-2.0 / MulanPSL —
  all contest-compliant) and record it.

Compliance hook:
First commit must record baseline repo + exact upstream commit hash + license,
plus the AI-tooling disclosure (model names + usage). See GIT_WORKFLOW.

### DECISION-002: Architecture Order

Status: DECIDED 2026-06-08 (by Claude) — RISC-V first, LoongArch aligned per group.

Decision:
Get the full loop (build → QEMU → markers → clean exit → pass a group) green on
RISC-V first, then port/align that same group to LoongArch before moving on.
Do not let LoongArch drift far behind: align per test group, not at the very end.

Reason:
The contest requires both `kernel-rv` and `kernel-la`, but building one real
boot/test loop first reduces surface area and avoids false progress. Because the
chosen baseline (Starry) is natively dual-arch, per-group LA alignment stays cheap
if done continuously rather than deferred.

