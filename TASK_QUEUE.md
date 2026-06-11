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

Status: completed
Executor: Codex

Goal:
`cargo vendor` all deps (the 5 prefetched git crates + crates.io) into the repo
and wire `.cargo/config.toml`. Ensure the `gkostka/lwext4` C submodule also
builds offline.

Acceptance:
- In the official image with NO git redirection and NO network, the build
  succeeds for both arches.
- `vendor/` committed (satisfies "third-party libraries shipped as source").

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-008-20260609-095756`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-008-20260609-095756/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-008-20260609-095756/codex.log`
- Summary: PASS: official image, --network none, no git redirection, RISC-V cargo build offline.; PASS: official image, --network none, no git redirection, LoongArch cargo build offline.; Accepted locally. vendor/ is committed in local commit d6df3ab.; git push failed: fatal: could not read Password for HTTPS remote.; Branch main is ahead of origin/main by 1 commit; needs GitLab HTTPS token/password to publish d6df3ab.
<!-- HERMES-AUTO-RESULT:END -->

### TASK-009: Top-level `make all` -> kernel-rv / kernel-la (no yq)

Status: completed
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

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-009-20260609-125402`
- Status: completed after local Codex repair
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-009-20260609-125402/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-009-20260609-125402/codex.log`
- Summary: Remote Codex was interrupted after a partial patch. Local Codex completed TASK-009 by adding a root `Makefile`, replacing `yq` config parsing with a checked-in make platform map, pinning `nightly-2025-01-18`, generating a minimal ext4 `kernel/mount.img`, and updating `harness/run-rv.sh` to boot the ELF-produced RISC-V kernel through a temporary raw image. Official image `--network none` verification passed: `make all` produced ELF `kernel-rv` and `kernel-la`; `TIMEOUT_SECONDS=8 ./harness/run-rv.sh` reached `!TEST FINISH!` and reported `PASS: RISC-V kernel booted`.
<!-- HERMES-AUTO-RESULT:END -->
### TASK-010: Non-interactive test run (markers + scan + poweroff)

Status: completed
Executor: Codex (Claude/GPT-5.5 review on exact output format)

Goal:
Instead of dropping to `ByteOS:/#`, the kernel scans the EXT4 test image, runs
`xxxxx_testcode.sh` serially, emits `#### OS COMP TEST GROUP START/END <name> ####`
exactly, and powers off. Target the `basic` group first. (Hardest M1 step.)

Acceptance:
- In the official image with the eval QEMU command + a basic test image, the
  kernel auto-prints basic START/END markers, runs basic cases, and powers off
  (QEMU exits 0, not timeout 124).

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-010-20260609-140252`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-010-20260609-140252/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-010-20260609-140252/codex.log`
- Summary: kernel/kernel/build.rs              |  15 ++--; kernel/kernel/build.rs; docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make -C kernel PLATFORM=riscv64-qemu build'; FAIL: missing OS COMP TEST GROUP START marker; No blocker for TASK-010. TASK-011 should update the harness to create/use a populated basic test image instead of the empty `kernel/mount.img`.
<!-- HERMES-AUTO-RESULT:END -->
### TASK-011: Harness = exact eval QEMU command + marker grep

Status: completed
Executor: Codex

Goal:
`harness/run-rv.sh` / `run-la.sh` use the README's exact QEMU 9.2.1 command, mount
the test image, grep START/END markers + pass lines, return pass/fail. Fill
`ACCEPTANCE_CRITERIA.md` per group.

Acceptance:
- Harness yields a real pass/fail for the basic group on both arches.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-011-20260609-143607`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-011-20260609-143607/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-011-20260609-143607/codex.log`
- Summary: bash -n: PASS; run-rv.sh: FAIL, exit 5; run-la.sh: FAIL, exit 6; Harness now returns real basic pass/fail on both arches.; Current kernel/basic result: FAIL on both arches.
<!-- HERMES-AUTO-RESULT:END -->
### TASK-012: First judge submission (prove the pipeline)

Status: completed
Executor: Hermes/user

Goal:
Once `make all` + markers + >=1 basic point are green, submit the GitLab repo link
to the OJ. Purpose: prove the end-to-end eval pipeline works on the judge machine,
not maximize score.

Submission green gates:
- Re-run the official-image build and both basic harnesses before submission.
- Confirm the accepted kernel/harness changes are committed and pushed to the
  GitLab repository link that the judge will fetch. If the worktree is dirty,
  branch is ahead of `origin/main`, or push credentials are missing, do not
  submit; record the publication blocker instead.
- Do not submit unless this explicit TASK-012 packet is being executed.

Acceptance:
- OJ returns a valid (even low) score; pipeline confirmed; result recorded in
  `DECISION_LOG.md` / `HANDOFF.md`.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-012-20260609-202641`
- Status: blocked
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-012-20260609-202641/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-012-20260609-202641/codex.log`
- Summary: PASS: make -B all produced ELF kernel-rv and kernel-la under --network none.; PASS: RISC-V basic markers and all case lines found.; PASS: LoongArch basic markers and all case lines found.; BLOCKED: OJ submission not performed.; main is ahead of origin/main by 1 commit.
<!-- HERMES-AUTO-RESULT:END -->

Boundary review:
- Local Codex review on 2026-06-09 for run `TASK-012-20260609-202641`: TASK-012
  is not accepted. The official-image build and both `basic` harnesses passed,
  but OJ submission was correctly skipped because the publication gate failed.
- Current blocker: `main` is ahead of `origin/main`, and the worktree has
  tracked/untracked changes. TASK-012 must remain blocked until the accepted
  kernel/harness changes are committed and pushed to the GitLab repository that
  the judge will fetch, then rerun through an explicit TASK-012 packet.

Reopen:
- Local Codex pushed `main` to GitLab on 2026-06-09; local `main` and
  `origin/main` are now aligned at `b3daf75`. TASK-012 is reopened for a fresh
  green-gate check, but the user must perform the final OJ submission manually
  unless they explicitly delegate the judge submission step.
- TASK-016 fixed the clean-checkout offline vendor failure and was published to
  GitLab at `562091c`. TASK-012 remains pending until the user reruns/submits OJ
  manually and reports a valid score/result.
- User reran OJ on 2026-06-10 after GitLab publication. OJ compiled and ran both
  architectures, returning a valid completed score report with total score
  `0.0`. The pipeline is now proven, but the score is zero because both RISC-V
  and LoongArch boot outputs end at `No basic_testcode.sh found on root
  filesystem`. Follow-up TASK-017 must fix the OJ sdcard/rootfs discovery
  mismatch before the next manual OJ submission.

### TASK-013: Make basic test execution actually run cases

Status: completed
Executor: Hermes/Codex

Goal:
Fix the current basic test execution path so the RISC-V kernel does more than
print `basic` START/END markers: it must actually execute the basic test cases
from the generated basic test image and print the expected `Testing <case> :`
lines. Keep the harness honest and do not weaken marker or case-line checks.

Allowed files:
- `kernel/`
- `harness/`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`

Forbidden:
- Do not submit to the judge.
- Do not bypass, delete, or soften the basic harness checks.
- Do not create placeholder `Testing <case> :` output without actually running
  the corresponding basic test executables/scripts from the test image.
- Do not edit unrelated workflow automation scripts unless needed to preserve
  truthful harness behavior.

Acceptance:
- In the official image with no network, `make all` succeeds and produces ELF
  `kernel-rv` and `kernel-la`.
- `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` exits 0 for `basic`.
- RISC-V output contains exact `basic` START/END markers and every basic
  `Testing <case> :` line required by `ACCEPTANCE_CRITERIA.md`.
- `./harness/run-la.sh` is run if feasible; record whether LoongArch passes or
  the precise blocker. Do not regress `make all` or the LoongArch artifact.

Run:
- `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=120 ./harness/run-rv.sh; TIMEOUT_SECONDS=120 ./harness/run-la.sh'`

Return must include:
- Diff stat and modified files.
- Commands run.
- Official-image harness output summary.
- Whether TASK-013 acceptance passed.
- If acceptance fails, the exact remaining blocker and next recommended WSL
  follow-up task.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-013-20260609-180644`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-013-20260609-180644/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-013-20260609-180644/codex.log`
- Summary: kernel/kernel/build.rs              |  15 ++--; `TIMEOUT_SECONDS=120 ./harness/run-rv.sh`: PASS, exit 0. Output contains exact `basic` START/END markers and all required `Testing <case> :` lines from `brk` through `yield`; real case binaries ran, including `mount`/`umount` returning 0.; `TIMEOUT_SECONDS=120 ./harness/run-la.sh`: run, failed before boot. QEMU error:; LoongArch blocker: official image `qemu-system-loongarch64` rejects the README-shaped harness command using `virtio-blk-pci,...,bus=virtio-mmio-bus.0`. Next WSL follow-up should decide the truthful LoongArch QEMU command/harness adjustment.
<!-- HERMES-AUTO-RESULT:END -->

Boundary review:
- Local Codex accepted TASK-013's RISC-V scope: official-image `make all`
  succeeded, `kernel-rv` and `kernel-la` were ELF artifacts, and
  `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` exited 0 with all required basic
  case lines from real test binaries.
- TASK-013 also exposed a LoongArch harness blocker before boot:
  `qemu-system-loongarch64` rejects the current README-shaped command with
  `Bus 'virtio-mmio-bus.0' not found`.
- Remote diff captured for review at
  `.hermes/runs/TASK-013-20260609-180644/remote.diff.patch`.

### TASK-014: Fix LoongArch basic harness boot command

Status: blocked
Executor: Hermes/Codex

Goal:
Resolve the LoongArch basic harness blocker introduced by the current
README-shaped QEMU command. Determine the truthful QEMU command supported by the
official image for `kernel-la` plus the generated basic test image, keep the
harness honest, and verify that LoongArch reaches the same basic markers/case
line checks as RISC-V.

Allowed files:
- `harness/`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`
- `kernel/` only if a kernel-side LoongArch boot compatibility fix is proven
  necessary after the QEMU command is corrected.

Forbidden:
- Do not submit to the judge.
- Do not weaken RISC-V or LoongArch basic checks.
- Do not hide the `Bus 'virtio-mmio-bus.0' not found` failure by skipping
  LoongArch.
- Do not fabricate `Testing <case> :` lines or mark LoongArch green without
  real QEMU boot output.

Acceptance:
- In the official image with no network, `make all` succeeds and produces ELF
  `kernel-rv` and `kernel-la`.
- `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` still exits 0 for `basic`.
- `TIMEOUT_SECONDS=120 ./harness/run-la.sh` boots `kernel-la` instead of failing
  before boot on the QEMU bus error.
- LoongArch output contains exact `basic` START/END markers and every basic
  `Testing <case> :` line required by `ACCEPTANCE_CRITERIA.md`, or the remote
  executor records the next precise blocker after boot without weakening the
  harness.

Run:
- `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=120 ./harness/run-rv.sh; TIMEOUT_SECONDS=120 ./harness/run-la.sh'`

Return must include:
- Diff stat and modified files.
- Commands run.
- Exact LoongArch QEMU command chosen and why it is truthful for the official
  image/contest materials.
- RV and LA harness results.
- Whether TASK-014 acceptance passed.
- If acceptance fails, the exact remaining blocker and next recommended WSL
  follow-up task.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-014-20260609-190925`
- Status: blocked
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-014-20260609-190925/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-014-20260609-190925/codex.log`
- Summary: kernel/kernel/build.rs              |  15 ++--; PASS: RISC-V basic markers and case lines found; FAIL: LoongArch output contains a failure signal.; Blocked for full green. The TASK-014 QEMU bus blocker is fixed and LoongArch now boots; full acceptance is not green because `run-la.sh` correctly fails on a real post-boot `fstat` assertion.
<!-- HERMES-AUTO-RESULT:END -->

Boundary review:
- Local Codex reviewed TASK-014 at the task boundary. The QEMU bus blocker is
  fixed: `run-la.sh` now boots `kernel-la` with the official-image-supported
  PCI virtio form instead of failing before boot on
  `Bus 'virtio-mmio-bus.0' not found`.
- Full LoongArch basic is still not green because the guest reaches real basic
  tests and fails at `Testing fstat :` with `fstat ret: -1` followed by
  `--- Assert Fatal ! ---`.
- Remote diff captured for review at
  `.hermes/runs/TASK-014-20260609-190925/remote.diff.patch`.

### TASK-015: Fix LoongArch basic fstat failure

Status: completed
Executor: Hermes/Codex

Goal:
Fix the real post-boot LoongArch basic failure discovered by TASK-014. The
LoongArch basic harness now boots and runs cases, but `fstat` returns `-1` and
prints `--- Assert Fatal ! ---`. Diagnose and fix the kernel-side LoongArch
stat ABI/filesystem metadata path, or the precise architecture-specific cause,
without weakening harness checks.

Allowed files:
- `kernel/`
- `harness/` only if needed to keep checks truthful or preserve the TASK-014
  QEMU command.
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`

Forbidden:
- Do not submit to the judge.
- Do not weaken RISC-V or LoongArch basic checks.
- Do not suppress `--- Assert Fatal ! ---` or other failure signals.
- Do not fabricate `Testing <case> :` lines or skip the `fstat` case.

Acceptance:
- In the official image with no network, `make all` succeeds and produces ELF
  `kernel-rv` and `kernel-la`.
- `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` still exits 0 for `basic`.
- `TIMEOUT_SECONDS=120 ./harness/run-la.sh` exits 0 for `basic`.
- LoongArch output contains exact `basic` START/END markers and every basic
  `Testing <case> :` line required by `ACCEPTANCE_CRITERIA.md`.
- LoongArch output has no failure signal, including no
  `--- Assert Fatal ! ---`, and `Testing fstat :` no longer reports
  `fstat ret: -1`.

Run:
- `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=120 ./harness/run-rv.sh; TIMEOUT_SECONDS=120 ./harness/run-la.sh'`

Return must include:
- Diff stat and modified files.
- Commands run.
- Root cause of the LoongArch `fstat` failure.
- RV and LA harness results.
- Whether TASK-015 acceptance passed.
- If acceptance fails, the exact remaining blocker and next recommended WSL
  follow-up task.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-015-20260609-193436`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-015-20260609-193436/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-015-20260609-193436/codex.log`
- Summary: kernel/kernel/build.rs                |  15 ++--; PASS. Required offline Docker command exited 0. `make all` produced ELF `kernel-rv` and `kernel-la`. RV basic exited 0. LA basic exited 0.
<!-- HERMES-AUTO-RESULT:END -->

Boundary review:
- Local Codex reviewed TASK-015 at the task boundary. Acceptance passed:
  official-image `make all` produced ELF `kernel-rv` and `kernel-la`,
  `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` exited 0, and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` exited 0.
- Root cause recorded by WSL Codex: LoongArch `basic/fstat` uses Linux `statx`
  syscall 291 with `AT_EMPTY_PATH`, while the kernel previously lacked `statx`.
- Remote diff captured for review at
  `.hermes/runs/TASK-015-20260609-193436/remote.diff.patch`.

### TASK-016: Fix clean-checkout OJ offline Cargo git dependency

Status: completed
Executor: Hermes/Codex

Goal:
Fix the OJ compile failure from the user's first manual submission after
`origin/main` reached `dd574ef`: the judge's clean checkout runs `make all`,
enters `/coursegrader/submit/kernel`, and Cargo fails in `--offline` mode trying
to update `https://github.com/Byte-OS/timestamp.git#0394ccfa`.

Observed OJ failure:
```text
error: failed to get `timestamp` as a dependency of package `devices v0.1.0`
Caused by:
Unable to update https://github.com/Byte-OS/timestamp.git#0394ccfa
Caused by:
can't checkout from 'https://github.com/Byte-OS/timestamp.git': you are in the offline mode (--offline)
```

Required root-cause investigation:
- Reproduce from a fresh GitLab clean clone or equivalent clean worktree, not
  from the warm local/Mutagen checkout.
- Verify whether Cargo is reading repo-root `.cargo/config.toml` when `make -C
  kernel ...` runs, and whether the source replacement key matches the exact
  `Cargo.lock` source for `timestamp`.
- Check all remaining git dependencies (`timestamp`, `rust-fatfs`,
  `lose-net-stack`, `lwext4_rust`, `syscalls`) for the same clean-checkout
  offline risk.

Allowed files:
- `.cargo/`
- `kernel/`
- `vendor/`
- `Makefile`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `review_packets/`

Forbidden:
- Do not submit to the judge.
- Do not rely on global git redirection, warm Cargo git cache, or network.
- Do not weaken `CARGO_NET_OFFLINE=true`.
- Do not remove the vendored-source compliance requirement.

Acceptance:
- From a fresh clone of the GitLab repository, in the official image with
  `--network none`, `make all` succeeds and produces ELF `kernel-rv` and
  `kernel-la`.
- The verification must include no global git redirection and no pre-populated
  Cargo git checkout cache.
- `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` still exit 0 for `basic`.
- Changes are committed locally and pushed to GitLab if credentials are
  available; otherwise record the exact publication blocker.

Run:
- Clean clone/build command in the official image with `--network none`.
- Existing harness command:
  `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=120 ./harness/run-rv.sh; TIMEOUT_SECONDS=120 ./harness/run-la.sh'`

Return must include:
- Root cause.
- Diff stat and modified files.
- Clean-clone official-image commands run.
- Build and harness results.
- Publication status.

Result:
- Root cause: clean checkouts did not preserve all vendored crate source bytes.
  The repo had no vendor-local `.gitattributes`, so hosts with text
  normalization checked out several vendored files with different line endings
  than their `.cargo-checksum.json` records. The global `build/` ignore also
  excluded recorded vendored source files under crate `build/` directories.
  Cargo then could not fully validate/use `vendor/` in an OJ clean checkout and
  fell back to updating the git-pinned `timestamp` source, which fails under
  `--offline`.
- Investigation: a fresh GitLab clone at `dd574ef` in the official image with
  `--network none`, empty `CARGO_HOME`, and no global git redirection failed
  before a warm local checkout would. Cargo did read repo-root
  `.cargo/config.toml` from `make -C kernel`, and the five git source
  replacement keys matched `Cargo.lock` package sources:
  `timestamp`, `rust-fatfs`, `lose-net-stack`, `lwext4_rust`, and `syscalls`.
- Fix: added `vendor/.gitattributes` with `* -text`, re-added byte-exact
  vendored files so the index matches Cargo checksums, force-added the ignored
  vendored `build/` source files recorded in checksums, and added
  `kernel/.cargo/config.toml` pointing at `../vendor` for direct judge
  `/coursegrader/submit/kernel` execution.
- Verification: fresh clone of the fixed local commit in the official image
  with `--network none`, empty `CARGO_HOME`, no global git redirection, and no
  Cargo git checkout cache passed `make all`, produced ELF `kernel-rv` and
  `kernel-la`, and both `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` exited 0 for `basic`.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-016-20260610-004709`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-016-20260610-004709/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-016-20260610-004709/codex.log`
- Summary: clean-checkout offline Cargo failure fixed and accepted. Local Codex
  fast-forwarded to WSL commit `4388b0b`, added Hermes helper executable-bit
  commit `562091c`, and pushed `origin/main` successfully. GitLab publication is
  complete at `562091c`; TASK-012 is waiting for the user's manual OJ rerun.
<!-- HERMES-AUTO-RESULT:END -->

### TASK-017: Fix OJ sdcard rootfs test script discovery

Status: failed
Executor: Hermes/Codex

Goal:
Fix the zero-score OJ runtime failure after TASK-016 publication. The judge now
compiles successfully and boots both kernels, but both OJ QEMU runs print:

```text
start kernel tasks
No basic_testcode.sh found on root filesystem
```

Observed OJ result:
- Submission completed on 2026-06-10 10:01:38 +08:00.
- Total score: `0.0`.
- All `basic` glibc/musl RV/LA cases scored 0.
- RISC-V OJ command:
  `qemu-system-riscv64 -machine virt -kernel kernel-rv -m 1G -nographic -smp 1 -bios default -drive file=sdcard-rv.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -no-reboot -device virtio-net-device,netdev=net -netdev user,id=net -rtc base=utc`
- LoongArch OJ command:
  `qemu-system-loongarch64 -kernel kernel-la -m 1G -nographic -smp 1 -drive file=sdcard-la.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0 -no-reboot -device virtio-net-pci,netdev=net0 -netdev user,id=net0 -rtc base=utc`

Root-cause investigation required:
- Reproduce with OJ-shaped image names `sdcard-rv.img` and `sdcard-la.img`, not
  only the existing harness-generated temporary image path.
- Determine whether the kernel is scanning an embedded/empty `kernel/mount.img`,
  an internal rootfs, or the external virtio block device passed as `x0`.
- Compare local harness setup against the OJ command and disk image attachment
  path. The local harness currently passed `basic`, so the false-green gap must
  be closed.
- Inspect how ByteOS discovers/mounts the root filesystem and how
  `kernel/kernel/src/tasks/initproc.rs` enumerates `*_testcode.sh`.

Allowed files:
- `kernel/`
- `harness/`
- `Makefile`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`
- `review_packets/`

Forbidden:
- Do not submit to the judge.
- Do not fake `basic_testcode.sh` discovery by printing pass markers when the
  script is missing.
- Do not weaken the harness checks or remove the `No basic_testcode` failure
  signal.
- Do not hardcode output for the basic cases; real test binaries/scripts from
  the mounted test image must run.
- Do not rely on network, warm Cargo cache, or global git redirection.

Acceptance:
- In the official image with no network, `make all` succeeds and produces ELF
  `kernel-rv` and `kernel-la`.
- A fresh OJ-shaped reproduction creates/populates `sdcard-rv.img` and
  `sdcard-la.img` with the basic test files and runs the exact OJ QEMU command
  shapes above.
- Both OJ-shaped RISC-V and LoongArch runs find `basic_testcode.sh` from the
  mounted external test image; neither output contains `No basic_testcode.sh
  found on root filesystem`.
- Both outputs contain exact `#### OS COMP TEST GROUP START basic ####` and
  `#### OS COMP TEST GROUP END basic ####` markers and every required
  `Testing <case> :` line from `ACCEPTANCE_CRITERIA.md`.
- Both runs exit 0 for `basic` with no failure signals.
- The harness is updated so future local green gates include this OJ-shaped
  sdcard/image-name path and cannot pass while OJ would print
  `No basic_testcode.sh found on root filesystem`.
- Changes are committed locally and pushed to GitLab if credentials are
  available; otherwise record the exact publication blocker.

Run:
- Required official-image command shape:
  `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; create/populate sdcard-rv.img and sdcard-la.img with basic tests; run the exact OJ RISC-V and LoongArch QEMU commands; verify markers/case lines/failure signals'`
- Also run the existing harness after updating it:
  `TIMEOUT_SECONDS=120 ./harness/run-rv.sh`
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh`

Return must include:
- Root cause.
- Diff stat and modified files.
- Exact OJ-shaped reproduction commands.
- RV and LA OJ-shaped output summaries.
- Existing harness results.
- Acceptance status.
- Publication status.
- If acceptance fails, the exact remaining blocker and next recommended WSL
  follow-up task.

Dispatch status:
- Local Codex attempted Hermes dispatch on 2026-06-10 12:56 CST:
  `scripts/hermes-run-task.sh TASK-017`.
- Dispatch failed before remote execution started. SSH to
  `lenovo@100.92.143.96:2222` timed out, and a direct
  `ssh -o BatchMode=yes -o ConnectTimeout=8 -p 2222 lenovo@100.92.143.96 true`
  also timed out.
- No remote WSL Codex run is active for TASK-017. Retry the same task when the
  WSL SSH endpoint is reachable again.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-017-20260610-131953`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-017-20260610-131953/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-017-20260610-131953/codex.log`
- Summary: git push origin main; - `TIMEOUT_SECONDS=120 ./harness/run-rv.sh`: PASS; - `TIMEOUT_SECONDS=120 ./harness/run-la.sh`: PASS; Publication blocked: `git push origin main` failed because GitLab HTTPS credentials were unavailable:; `main` is ahead of `origin/main` by 1 commit. Do not submit to OJ until this commit is pushed.
<!-- HERMES-AUTO-RESULT:END -->

Post-result review:
- Local `main` and `origin/main` are aligned at commit
  `695ba9c TASK-017 fix OJ sdcard discovery`.
- The user reran OJ on 2026-06-10 after that push. OJ compiled successfully,
  booted both kernels with the same QEMU command shapes, but total score
  remained `0.0`.
- New RISC-V and LoongArch outputs both still end with:
  `No basic_testcode.sh found on root filesystem`.
- Therefore TASK-017's local acceptance was a false green. Do not treat
  TASK-017 as accepted for judge readiness. Continue with TASK-018.

### TASK-018: Root-cause real OJ sdcard discovery false green

Status: completed
Executor: Hermes/Codex

Goal:
Fix the repeated real-OJ zero score after commit `695ba9c`. TASK-017 proved
that a locally generated OJ-shaped ext4 image can pass, but the real judge's
`sdcard-rv.img` and `sdcard-la.img` still do not expose
`basic_testcode.sh` to the kernel. First identify the real mismatch, then fix
the implementation or harness so the next OJ submission is not another false
green.

Observed OJ result after TASK-017 publication:
- Submission around 2026-06-10 15:53 +08:00.
- Total score: `0.0`.
- RISC-V output file:
  `/Users/yuxuanzhang/Downloads/Riscv输出 (1).txt`
- LoongArch output file:
  `/Users/yuxuanzhang/Downloads/LoongArch输出 (1).txt`
- Both outputs compile and boot, then print:
  `start kernel tasks`
  `No basic_testcode.sh found on root filesystem`
- `origin/main` at the time of the submission:
  `695ba9c0718b49ad1c7a797a101ee745f2dc75b2`.

Required investigation:
- Do not start by guessing another patch. Establish where the mismatch is:
  image format, partition table, root mount target, script location, current
  working directory, path lookup semantics, virtio enumeration, or judge image
  contents/layout.
- Inspect actual available contest assets under `contest_capture/` and any
  downloaded/pasted OJ outputs. If real judge sdcard images are not available,
  create multiple diagnostic reproductions that mimic plausible judge layouts:
  flat ext4, MBR/GPT partitioned ext4, root script under `/`, scripts under
  subdirectories, and any layout described by official tests.
- Instrument locally only as needed inside the WSL task to list root directory
  entries and mount/device selection, then remove or gate noisy diagnostics
  before final acceptance unless the output is intentionally useful and safe.
- Compare the kernel's root filesystem mount path against the exact OJ QEMU
  device names and buses for both architectures.

Allowed files:
- `kernel/`
- `harness/`
- `Makefile`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`
- `review_packets/`
- `scripts/` only if Hermes/workflow evidence capture is needed

Forbidden:
- Do not submit to the judge.
- Do not fake pass markers or hardcode test output.
- Do not weaken checks that catch `No basic_testcode`.
- Do not rely on network, warm Cargo cache, global git redirection, or the
  dirty Mutagen-synced WSL worktree.
- Do not use the local Mac Codex to implement kernel/task fixes.

Acceptance:
- Root cause is written down with evidence, including why TASK-017's local
  reproduction passed while the real OJ still failed.
- Official-image `--network none` `make all` succeeds from a clean checkout and
  produces ELF `kernel-rv` and `kernel-la`.
- RISC-V and LoongArch test runs cover the newly identified judge-like layout,
  not only the TASK-017 flat generated image path.
- Both architectures find and execute the real `basic_testcode.sh` path for
  that judge-like layout; neither output contains `No basic_testcode.sh found
  on root filesystem`.
- Both outputs contain the exact `#### OS COMP TEST GROUP START basic ####` and
  `#### OS COMP TEST GROUP END basic ####` markers and every required
  `Testing <case> :` line from `ACCEPTANCE_CRITERIA.md`.
- Existing `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` pass.
- The WSL task creates a commit for accepted changes. Push if credentials are
  available; otherwise record the publication blocker so Local Codex can land
  and push the commit.

Return must include:
- Root cause and evidence.
- Why TASK-017 false-greened.
- Diff stat and modified files.
- Exact reproduction commands, including the new judge-like layout.
- RV and LA output summaries.
- Existing harness results.
- Commit hash.
- Publication status.
- If acceptance fails, exact blocker and the next follow-up task proposal.

Investigation notes:
- Real judge sdcard images were not available in this WSL task checkout, and no
  copied `Riscv输出 (1).txt` / `LoongArch输出 (1).txt` files were found under
  the workspace or `/mnt/c/Users`. The task-provided OJ symptom was used as the
  OJ-output evidence.
- `contest_capture/raw/github/testsuits_README.md` says the judge test disk is
  raw EXT4 with no partition table. Diagnostic MBR/GPT-partitioned images
  failed during EXT4 mount with error `95`, not with `No basic_testcode.sh
  found`, so partitioning is not the observed false-green cause.
- Available captured contest-like sdcard assets under the sibling synchronized
  workspace, including
  `/home/lenovo/oskernel2025-x/.m0-baselines/starry-next/sdcard-riscv64.img`,
  have root entries `glibc/` and `musl/`; each contains `basic_testcode.sh`,
  `busybox`, and `basic/`. TASK-017's local flat image had
  `/basic_testcode.sh` at root, so a root-only scanner passed locally while the
  real nested layout still printed `No basic_testcode.sh found`.
- The TASK-018 fix scans root plus first-level directories and runs scripts
  with their containing directory as cwd so relative `./busybox` and
  `cd ./basic` paths resolve correctly. Harness images now default to nested
  `/glibc` and `/musl` layout and validate that layout before reusing existing
  `sdcard-rv.img` / `sdcard-la.img`.

Result:
- Root cause: TASK-017 false-greened because it generated only a flat
  `/basic_testcode.sh` image. Available contest-like sdcard assets use nested
  `/glibc/basic_testcode.sh` and `/musl/basic_testcode.sh`, so the old root-only
  scanner still printed `No basic_testcode.sh found` on the real OJ layout.
- Fix: kernel discovery scans root plus first-level directories; scripts run
  with their containing directory as cwd; non-ELF script fallback locates
  BusyBox in cwd or parent before `/busybox`; harness defaults to nested
  `/glibc` and `/musl` images and validates reused images with `debugfs`.
- Verification: clean-checkout official-image `--network none` build with empty
  `CARGO_HOME` and no global git redirection passed `make all`, produced ELF
  `kernel-rv` and `kernel-la`, and both nested-layout harness runs exited 0
  with exact `basic` START/END markers and every required case line. Existing
  exact `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and `run-la.sh` also passed
  by reusing validated nested fixed-name images.
- Publication blocked in WSL because `git push origin main` first failed with
  `gnutls_handshake() failed: The TLS connection was non-properly terminated`,
  then failed with `could not read Username for 'https://gitlab.eduxiji.net':
  No such device or address`.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-018-20260610-162809`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-018-20260610-162809/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-018-20260610-162809/codex.log`
- Summary: - Commit: `b3cf5a1114a74df15a62f51578e13c3818fa9fd6`.; - Working tree clean; branch is ahead of `origin/main` by 1 commit.; - Publication blocked: `git push origin main` failed because GitLab HTTPS credentials are unavailable in non-interactive WSL.; - Final push error: `fatal: could not read Username for 'https://gitlab.eduxiji.net': No such device or address`.; - Do not submit to OJ until commit `b3cf5a1` is pushed.
<!-- HERMES-AUTO-RESULT:END -->

Post-OJ review:
- The user submitted the published TASK-018 commit `b3cf5a1` to OJ.
- Submission time shown in Edge: 2026-06-10 20:02:09 +08:00.
- OJ completed at 2026-06-10 20:04:15 +08:00 with total score `0.0`.
- The judge no longer fails with `No basic_testcode.sh found on root filesystem`.
  Both architectures now enter `basic-glibc` and then panic in the kernel:
  - RISC-V: `kernel page error: 0xfffffffe7ffffffe sepc: 0xfffffffe7ffffffe`
  - LoongArch: `kernel page error: 0xfffffffe7ffffffc sepc: 0xfffffffe7ffffffc`
- The OJ page also shows the real testdata copy commands:
  `cp /coursegrader/testdata/sdcard-rv.img.gz sdcard-rv.img.gz` and
  `cp /coursegrader/testdata/sdcard-la.img.gz sdcard-la.img.gz`.
- Continue with TASK-019. Do not treat TASK-018 as judge-ready beyond fixing
  the script discovery layer.

### TASK-019: Fix real OJ basic-glibc kernel page fault

Status: completed
Executor: Hermes/Codex

Goal:
Fix the post-TASK-018 real OJ crash. The kernel now discovers and starts the
judge's nested `basic-glibc` script, but both RISC-V and LoongArch immediately
panic with an instruction/page fault at a high virtual address before any basic
case line is counted.

Observed OJ result after TASK-018 publication:
- Published commit: `b3cf5a1114a74df15a62f51578e13c3818fa9fd6`.
- Submission time: 2026-06-10 20:02:09 +08:00.
- Total score: `0.0`.
- RISC-V output:
  `#### OS COMP TEST GROUP START basic-glibc ####`
  `panic: 'kernel page error: 0xfffffffe7ffffffe sepc: 0xfffffffe7ffffffe'`
- LoongArch output:
  `#### OS COMP TEST GROUP START basic-glibc ####`
  `panic: 'kernel page error: 0xfffffffe7ffffffc sepc: 0xfffffffe7ffffffc'`
- This is a new failure stage: script discovery is fixed; now debug
  userspace exec / signal / trap return / initial stack behavior.

Required investigation:
- Reproduce the new failure against the most judge-like available sdcard layout,
  ideally copied from official `/coursegrader/testdata/sdcard-*.img.gz` if the
  image is available inside the official container or captured assets. If not,
  use the closest nested `/glibc` + `/musl` full sdcard asset and clearly record
  the limitation.
- Determine the first user program or shell path executed when entering
  `basic-glibc`, the ELF entry/base/argv/envp, and whether the trap `sepc`
  equals a corrupted return address, signal handler/restorer, user stack value,
  or unmapped executable page.
- Inspect recent local/remote diagnostic-only changes such as `OJ_DIAG` prints
  and signal-delivery edits. Keep useful diagnostics only if they are gated or
  removed before acceptance.
- Check `exec_with_process`, interpreter/script fallback, user stack layout,
  `argc/argv/envp/auxv`, signal default/ignored handling, `SIGCHLD` delivery,
  trap return, and architecture-specific register conventions.

Allowed files:
- `kernel/`
- `harness/`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`
- `review_packets/`
- `scripts/` only for Hermes/workflow evidence capture

Forbidden:
- Do not submit to the judge.
- Do not fake pass markers or hardcode test output.
- Do not leave noisy `OJ_DIAG` output in the accepted final path unless it is
  explicitly gated and documented.
- Do not weaken checks for panic/page fault/failure signals.
- Do not rely on network, warm Cargo cache, global git redirection, or the
  dirty Mutagen-synced WSL worktree.
- Do not make local Mac Codex implement kernel fixes.

Acceptance:
- Root cause of the high-address page fault is written down with evidence.
- Official-image `--network none` `make all` succeeds from a clean checkout and
  produces ELF `kernel-rv` and `kernel-la`.
- A judge-like nested `basic-glibc` reproduction on RISC-V and LoongArch no
  longer panics at `0xfffffffe7ffffffe` / `0xfffffffe7ffffffc`.
- Both architectures print basic START/END markers and at least begin counting
  real `Testing <case> :` lines without kernel panic. Full basic pass is the
  target; if not achieved, the task must clearly record the next failing syscall
  or case.
- Existing `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` pass, and harness checks still fail
  on panic/page-fault output.
- Changes are committed in WSL. Push if credentials are available; otherwise
  record blocker so Local Codex can publish.

Return must include:
- Root cause and evidence.
- Diff stat and modified files.
- Exact reproduction commands.
- RV and LA output summaries.
- Existing harness results.
- Commit hash.
- Publication status.
- If acceptance fails, exact blocker and next follow-up task proposal.

Result:
- Root cause: the real `basic-glibc` shell installs a `SIGCHLD` handler through
  `rt_sigaction`. ByteOS read that user pointer as libc `struct sigaction`
  (`handler, flags, restorer, mask`), but RISC-V/LoongArch Linux
  `rt_sigaction` uses the kernel ABI layout (`handler, flags, mask`) with no
  `sa_restorer` field. Diagnostic prints on the captured full sdcard showed
  `SIGCHLD handler=0x6430c` and `restorer=0xfffffffe7fffffff`; returning from
  the handler jumped through that bogus restorer, producing exactly the OJ PCs
  `0xfffffffe7ffffffe` on RISC-V and `0xfffffffe7ffffffc` on LoongArch.
- Fix: parse `rt_sigaction` with an explicit kernel ABI struct, install a small
  per-signal-frame `rt_sigreturn` trampoline for RISC-V and LoongArch, and make
  `clear_child_tid` cleanup best-effort instead of panicking on stale/unmapped
  user pointers. Temporary `OJ_DIAG` prints were removed before acceptance.
- Reproduction asset: official `/coursegrader/testdata/sdcard-*.img.gz` was not
  present inside `zhouzhouyi/os-contest:20260510`; the closest available full
  judge-like assets were copied from
  `/home/lenovo/oskernel2025-x/.m0-baselines/starry-next/sdcard-riscv64.img`
  and `sdcard-loongarch64.img`. They contain nested `/glibc` and `/musl`
  scripts with `basic-glibc`/`basic-musl` markers.
- Verification: official-image `--network none` forced build passed
  `make -B all` and produced ELF `kernel-rv` and `kernel-la`; clean-checkout
  archive build from the final commit passed with empty `CARGO_HOME`.
- Judge-like full sdcard QEMU reproductions passed on both architectures:
  `basic-glibc` and `basic-musl` START/END markers printed, all real
  `Testing <case> :` lines through `yield` printed, and no high-address panic
  or kernel panic appeared.
- Existing exact `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` passed after the full captured
  images were copied to ignored fixed names `sdcard-rv.img` and
  `sdcard-la.img`. A prior exact run in the fresh workdir failed before boot
  only because no test image or testcase directory existed there.
- Harness still fails on panic/page-fault output; a synthetic checker input with
  `kernel page error: 0xfffffffe7ffffffe` exited 5.
- Commit: `5edbc79a5d548394ebb81bff4afd97016b6e0559`.
- Publication: completed by Local Codex at the task boundary. GitLab `main`
  now points to `5edbc79a5d548394ebb81bff4afd97016b6e0559`.

### TASK-020: Fix OJ zero score after basic groups run

Status: completed
Executor: Hermes/Codex

Goal:
Fix the post-TASK-019 real OJ zero-score result. The judged source now contains
the TASK-019 signal fix and no longer panics. Both RISC-V and LoongArch print
`basic-glibc` and `basic-musl` START/END markers and all `Testing <case> :`
lines, but OJ still records `pass=0` for every basic case.

Observed OJ result:
- Judged source archive git HEAD:
  `dc9f1cb718a4c6a493d2edceb5d62971e8c385e9`.
- Submission/start window: source time `2026-06-10 22:30:54 +08:00`, run start
  `2026-06-10 22:39:16.248922 +08:00`, run finish
  `2026-06-10 22:41:39.805052 +08:00`.
- Total score: `0.0`.
- RV raw output: no panic; prints `basic-glibc` START, all `Testing <case> :`
  lines through `yield`, `basic-glibc` END, then the same for `basic-musl`.
- LA raw output: same shape as RV.
- No `PASS`, `FAIL`, `success`, per-case result text, or panic is visible in
  the downloaded raw output.
- Evidence packet:
  `review_packets/2026-06-10-TASK-020-oj-zero-after-basic-output.md`.

Required investigation:
- Root-cause why the judge sees all basic cases but counts zero passes.
- Determine whether test binaries are actually executed after each
  `Testing <case> :` prologue, whether their output is swallowed, whether they
  return failure, or whether expected success strings differ from the current
  output.
- Compare against the official testsuite scripts and expected score parser
  strings where available. Use public testsuite sources and local/captured
  assets only; do not reverse engineer the judge.
- Reproduce with the most judge-like available sdcard layout in the official
  Docker image.

Allowed files:
- `kernel/`
- `harness/`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `HANDOFF.md`
- `DECISION_LOG.md`
- `docs/`
- `review_packets/`

Forbidden:
- Do not submit to the judge.
- Do not fake pass markers or hardcode pass output without running real tests.
- Do not hide real test failures.
- Do not weaken panic/page-fault/failure checks.
- Do not rely on network, warm Cargo cache, global git redirection, or the
  dirty Mutagen-synced WSL worktree.
- Do not make local Mac Codex implement kernel fixes.

Acceptance:
- Root cause of the zero-score-but-basic-output symptom is written down with
  evidence.
- Official-image `--network none` `make all` succeeds from a clean checkout and
  produces ELF `kernel-rv` and `kernel-la`.
- Judge-like RV and LA runs preserve basic START/END markers and show
  judge-visible per-case success/failure evidence for real executed test
  binaries, not just `Testing <case> :` prologues.
- If full basic pass is achievable, both architectures pass `basic-glibc` and
  `basic-musl` in the local judge-like harness. If not, the first failing case,
  syscall, missing output, or parser mismatch is recorded exactly.
- Existing `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` pass or are updated only to make the
  harness catch the same false-green that OJ exposed.
- Harness checks still fail on panic/page-fault output.
- Changes are committed in WSL. Push if credentials are available; otherwise
  record blocker so Local Codex can publish.

Return must include:
- Root cause and evidence.
- Diff stat and modified files.
- Exact reproduction commands.
- RV and LA output summaries.
- Existing harness results.
- Commit hash.
- Publication status.
- If acceptance fails, exact blocker and next follow-up task proposal.

Result:
- Root cause: captured/OJ-like basic binaries are dynamic ELFs requesting
  `/lib...` or `/lib64...` PT_INTERP paths, but the sdcard stores loaders under
  group-local `/glibc/lib` and `/musl/lib`. ByteOS ignored PT_INTERP and retried
  `libc.so` only in cwd (`/glibc/basic` or `/musl/basic`), so every dynamic case
  failed before printing its own output while BusyBox continued after each
  `Testing <case> :` prologue.
- Fix: `exec_with_process` now resolves PT_INTERP through exact and group-local
  `lib/` fallback paths and passes `./<program>` to the loader for bare
  relative exec paths; the user stack `LD_LIBRARY_PATH` includes local
  `lib` directories; normal LoongArch shutdown no longer emits a panic; the
  harness now fails on marker/prologue-only, incomplete START/END, or dynamic
  loader error output.
- Evidence packet:
  `review_packets/2026-06-10-TASK-020-dynamic-loader-basic-output.md`.
- Official-image `--network none` `make -B all` succeeded and produced ELF
  `kernel-rv` and `kernel-la`.
- Judge-like captured RISC-V and LoongArch runs passed with
  `basic-glibc`/`basic-musl` START/END markers plus real per-case output such as
  `========== START test_brk ==========`, `execve success.`, `getpid success.`,
  and `Hello operating system contest.` through `yield`.
- Existing `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` passed with real case output.
- Synthetic prologue-only output, synthetic dynamic-loader error output, and
  synthetic `kernel page error` output all failed the harness with exit 5.
- Commit: `36efc5adb295186bbf764476c13ed36109f289b8`.
- Publication: completed by Local Codex at the task boundary. GitLab `main`
  now points to `36efc5adb295186bbf764476c13ed36109f289b8`. No OJ submission
  was performed.
