# Task Queue

Status values: `pending`, `in_progress`, `blocked`, `completed`, `failed`.

## Active Queue

### TASK-001: Initialize Workflow Scaffold

Status: completed
Executor: Codex

Goal:
Create the project coordination files and harness scaffold without choosing a
kernel baseline.

Allowed files:
- `PROJECT_GOAL.md`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `DECISION_LOG.md`
- `HANDOFF.md`
- `MODEL_ROUTING.md`
- `CODEX_RULES.md`
- `HERMES_RULES.md`
- `REMOTE_EXECUTION.md`
- `review_packets/`
- `harness/`
- `scripts/`

Forbidden:
- Do not choose or fork a baseline kernel.
- Do not create fake `kernel-rv` or `kernel-la` outputs.
- Do not claim the kernel harness passes without a real kernel.
- Do not delete `contest_capture/`.

Acceptance:
- Workflow documents exist.
- Harness script fails clearly when `kernel-rv` is absent.
- Handoff records current state and waiting decisions.

Codex return must include:
- Files changed.
- Commands run.
- Harness result.
- Open decisions.

### TASK-002: Initialize Git and First Compliance Commit

Status: completed
Executor: Codex

Goal:
Initialize git, add ignore rules, and commit the workflow scaffold with a
meaningful message and AI usage trailers.

Allowed files:
- `.gitignore`
- All files from TASK-001

Acceptance:
- `git status` is clean after commit.
- Commit message includes task id and AI usage trailers.

Result:
- Local git is initialized.
- Remote URL uses explicit HTTPS username `T2026104229910571`.
- Existing remote `Initial commit` was merged with local history.
- `main` was pushed successfully to GitLab.

### TASK-003: Confirm Remote Docker Execution Path

Status: completed
Executor: Hermes/Codex

Goal:
Verify that the official Docker image can be used on the remote machine reached
through `ssh -p 2222 lenovo@100.92.143.96`, with Mutagen syncing this workspace.

Allowed files:
- `REMOTE_EXECUTION.md`
- `HANDOFF.md`
- `AGENT_LOG.md`

Acceptance:
- Remote workspace path is known.
- `docker image inspect zhouzhouyi/os-contest:20260510` succeeds remotely, or
  the exact pull command/blocker is recorded.
- Remote architecture and Docker availability are recorded.

Result:
- Remote SSH works.
- Remote is WSL2 x86_64.
- `git` and `make` are available.
- Docker Engine is installed and working in WSL.
- Official Docker image `zhouzhouyi/os-contest:20260510` is loaded remotely with
  digest `sha256:85dec949df7cef41fd03d30c6ad69f952204540e18d2c62bced9d2e262fef12d`.
- Official-image QEMU build/boot probes have been run through Docker.

### TASK-004: Record Claude Strategy And Baseline Direction

Status: completed
Executor: Claude

Goal:
Choose from-scratch vs fork baseline, choose language, and confirm architecture
order.

Acceptance:
- `DECISION_LOG.md` records baseline, language, attribution requirements, and
  first milestone.
- `TASK_QUEUE.md` is updated with implementation tasks based on the decision.

Result:
- Fork strategy selected.
- Starry / starry-next family selected as primary direction.
- Rust selected as primary language.
- RISC-V first, LoongArch aligned per group.
- Exact upstream source/commit remains pending M0 real testing.

### TASK-005: Sync Strategic Plan Into Workflow Docs

Status: completed
Executor: Codex

Goal:
Persist Claude's macro strategy in project workflow documents without choosing
the exact baseline commit.

Allowed files:
- `STRATEGY.md`
- `PROJECT_GOAL.md`
- `TASK_QUEUE.md`
- `HANDOFF.md`
- `AGENT_LOG.md`

Acceptance:
- `STRATEGY.md` exists and records time constraints, ROI order, milestones,
  risks, and agent mapping.
- `PROJECT_GOAL.md` references the strategy.
- `TASK_QUEUE.md` includes M0 baseline diligence tasks.
- Changes are committed and pushed.

### TASK-006: M0 Baseline Diligence

Status: completed
Executor: Hermes/Codex with Claude/GPT-5.5 review

Goal:
Clone and test candidate baselines in the official environment, then lock the
exact baseline repository and commit.

Candidates:
- `oscomp/starry-next`
- `Starry-OS/StarryOS`
- `Byte-OS/ByteOS` as backup

Acceptance:
- Official Docker environment is available on remote or equivalent ground truth.
- RISC-V build/boot/test evidence is recorded for each candidate tested.
- LoongArch build/boot/test evidence is recorded for each candidate tested.
- License and upstream commit hash are recorded.
- `DECISION_LOG.md` is updated with the final locked baseline.
- First baseline attribution commit plan is written.

Result:
- `Byte-OS/ByteOS` is locked as the baseline at commit
  `06171525001d73f8660c9fb23b11690b32cefe3d`.
- Official-image execution is available in WSL.
- RISC-V and LoongArch both build and boot to the ByteOS shell prompt in the
  official image after dependency prefetch and local git redirection.
- See `docs/m0-baseline-results.md` for command-level evidence.

Current static result:
- Candidate clones exist in remote `.m0-baselines/` and are ignored by git.
- `oscomp/starry-next` commit:
  `85170046dd6beca4125969a2a43c9f7c2ae6e747`
- `Starry-OS/StarryOS` commit:
  `2e075accf4fb0aefdd1d252ebd9ccf29727d9923`
- `Byte-OS/ByteOS` commit:
  `06171525001d73f8660c9fb23b11690b32cefe3d`
- `starry-next` README confirms `make oscomp_run ARCH=riscv64` and
  `make oscomp_run ARCH=loongarch64`.
- `StarryOS` README confirms `make ARCH=riscv64 rootfs/build/run` and
  `make ARCH=loongarch64 rootfs/build/run`.
- `ByteOS` README confirms `make PLATFORM=riscv64-qemu run` and
  `make PLATFORM=loongarch64-qemu run`.

Dynamic result:
- Docker Engine is installed and working in remote WSL.
- Official image `zhouzhouyi/os-contest:20260510` is loaded in WSL with digest
  `sha256:85dec949df7cef41fd03d30c6ad69f952204540e18d2c62bced9d2e262fef12d`.
- `starry-next` RV reaches Cargo build but fails on inaccessible
  `Starry-OS/axprocess.git#f6f0d08f...`; macOS also sees GitHub authentication
  failure for that repository.
- `StarryOS` RV build stalls during `cargo axplat --version` because its
  `nightly-2026-02-25` toolchain/components are not present in the official
  image and WSL rustup bootstrap does not progress in the timebox.
- `ByteOS` RV needs `yq` and stalls on its requested `rust-analyzer` component;
  forcing the official image toolchain plus a temporary `yq` reaches Cargo build
  but times out fetching public git dependency `Byte-OS/timestamp`.
- Claude supplied a macOS-prefetched dependency bundle; Codex added the missing
  `gkostka/lwext4` submodule dependency and ran official-image ByteOS probes.
- ByteOS RV `justbuild` exits 0 and produces
  `target/riscv64gc-unknown-none-elf/release/kernel.bin`.
- ByteOS RV `run` boots QEMU to `ByteOS:/#`; exit 124 is expected because the
  harness timeout terminates the interactive shell.
- ByteOS LA `justbuild` exits 0 and produces
  `target/loongarch64-unknown-none/release/kernel.bin`.
- ByteOS LA `run` boots QEMU to `ByteOS:/#`; exit 124 is expected because the
  harness timeout terminates the interactive shell.
- Baseline is locked to ByteOS. M1 should wire contest `make all` outputs
  (`kernel-rv`, `kernel-la`) without relying on host `yq` or network fetches.

## M1 Queue — Baseline into Submittable Work

Goal of M1: ByteOS becomes a submittable contest work — `make all` at repo root
produces ELF `kernel-rv` + `kernel-la`, with NO `yq` and NO network at build
time, and the kernel boots non-interactively to run test scripts, emit the
`#### OS COMP TEST GROUP START/END <name> ####` markers, and power off.
Read `docs/PLAYBOOK.md` first. Dependency order: 007 -> 008 -> 009 -> (010, 011)
-> 012.

### TASK-007: Import ByteOS into the contest repo with attribution

Status: completed
Executor: Codex (Claude/GPT-5.5 review for license/attribution)

Goal:
Bring ByteOS source @ `06171525...` from `.m0-baselines/` into the contest repo.
Decide layout (repo root vs `kernel/` subdir) so it serves `make all`.

Acceptance:
- ByteOS source committed at the locked commit; `gkostka/lwext4` submodule included.
- Upstream LICENSE preserved; README/NOTICE states source repo + exact commit +
  license (baseline attribution).
- Commit message has baseline attribution + AI-usage trailer; `git status` clean.

Result:
- ByteOS imported under `kernel/` using an exact `git archive` of commit
  `06171525001d73f8660c9fb23b11690b32cefe3d`.
- `third_party/gkostka-lwext4` is included as a submodule pinned to
  `58bcf89a121b72d4fb66334f1693d3b30e4cb9c5`.
- `README.md` and `NOTICE.md` record baseline source, commit, import path,
  license state, and AI usage.
- Attribution commit: `51ac38c TASK-007 record ByteOS baseline attribution`.
- Note: ByteOS locked commit has no upstream `LICENSE`/`COPYING`/`NOTICE` file;
  `NOTICE.md` records this license risk.

### TASK-008: Vendor dependencies (offline + compliant)

Status: pending
Executor: Codex

Goal:
`cargo vendor` all deps (the 5 prefetched git crates + crates.io) into the repo
and wire `.cargo/config.toml`. Ensure the `gkostka/lwext4` C submodule also
builds offline.

Acceptance:
- In the official image with NO git redirection and NO network, the build
  succeeds for both arches.
- `vendor/` committed (satisfies "third-party libraries shipped as source").

### TASK-009: Top-level `make all` -> kernel-rv / kernel-la (no yq)

Status: pending
Executor: Codex

Goal:
Root Makefile `all` builds both arches and emits ELF `kernel-rv` + `kernel-la` at
repo root. Remove the `yq` dependency (freeze generated config into the repo or
replace the step). Pin toolchain to `nightly-2025-01-18`.
Note: use the ELF artifact (`target/<triple>/release/kernel`), not the `.bin`.

Acceptance:
- From a clean checkout in the official image, `make all` produces repo-root
  `kernel-rv` and `kernel-la`, both confirmed ELF via `file`.
- No `yq`, no network. `harness/run-rv.sh` boots the produced `kernel-rv`.

### TASK-010: Non-interactive test run (markers + scan + poweroff)

Status: pending
Executor: Codex (Claude/GPT-5.5 review on exact output format)

Goal:
Instead of dropping to `ByteOS:/#`, the kernel scans the EXT4 test image, runs
`xxxxx_testcode.sh` serially, emits `#### OS COMP TEST GROUP START/END <name> ####`
exactly, and powers off. Target the `basic` group first. (Hardest M1 step.)

Acceptance:
- In the official image with the eval QEMU command + a basic test image, the
  kernel auto-prints basic START/END markers, runs basic cases, and powers off
  (QEMU exits 0, not timeout 124).

### TASK-011: Harness = exact eval QEMU command + marker grep

Status: pending
Executor: Codex

Goal:
`harness/run-rv.sh` / `run-la.sh` use the README's exact QEMU 9.2.1 command, mount
the test image, grep START/END markers + pass lines, return pass/fail. Fill
`ACCEPTANCE_CRITERIA.md` per group.

Acceptance:
- Harness yields a real pass/fail for the basic group on both arches.

### TASK-012: First judge submission (prove the pipeline)

Status: pending
Executor: Hermes/user

Goal:
Once `make all` + markers + >=1 basic point are green, submit the GitLab repo link
to the OJ. Purpose: prove the end-to-end eval pipeline works on the judge machine,
not maximize score.

Acceptance:
- OJ returns a valid (even low) score; pipeline confirmed; result recorded in
  `DECISION_LOG.md` / `HANDOFF.md`.
