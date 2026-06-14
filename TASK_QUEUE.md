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

Post-OJ review (2026-06-11):
- The user submitted commit `37728d5` lineage (TASK-020 fix included) to OJ.
  Source time `2026-06-11 08:56:45`, run `08:57:13` to `08:59:54 +08:00`.
- OJ status: **Accepted. Total score 408.0** — first non-zero judge score.
- `basic` is FULL: glibc-la 102, glibc-rv 102, musl-la 102, musl-rv 102.
  All 32 cases pass on all four platform combinations.
- Every other group is `0`: busybox, lua, libctest (musl-only on the score
  page; glibc column is `-`), ltp, iozone, lmbench, libcbench, cyclictest,
  iperf, netperf. The score page has NO unixbench group — do not invest there.
- Root cause of the zeros is known and intentional:
  `kernel/kernel/src/tasks/initproc.rs` still does
  `scripts.retain(|s| s.group == "basic")`, so non-basic `*_testcode.sh` are
  never executed. Unrun groups score zero by contest rule.
- M1 is hereby CLOSED: `make all` -> ELF `kernel-rv`/`kernel-la`, OJ compile,
  dual-arch boot, sdcard discovery, dynamic-ELF basic execution, markers, and
  clean poweroff are all proven end-to-end on the real judge.

## M2 Queue — Unlock All Groups, Functional Green (TASK-021..025)

Mission: climb from 408 toward the 50,000-point goal. Deadline 2026-06-30.

Score map inferred from the 2026-06-11 OJ score page (row counts; exact
per-row weights are judge-side, refine after each real submission):
- basic 408 — DONE.
- busybox: 53 cmds x4 platform-runs — order of ~200 pts. Cheap, next.
- lua: 9 scripts x4 — order of ~40 pts. Cheapest full group.
- libctest: musl-only, ~110 static + ~110 dynamic, x2 arch — order of ~440.
- Performance groups (iozone 20, lmbench 36, libcbench 27, cyclictest 4,
  iperf 6, netperf 5 rows; x2 libc; scored relative to baselines) — order of
  a few hundred to ~1-2k pts total once they emit parseable numbers.
- ltp: score table is empty until something runs; LTP `testcases/bin` holds
  on the order of a thousand cases x4 platform-runs. This is the ONLY pool
  big enough to carry a 50k goal. Functional + performance groups fully green
  are worth only ~2-3k. Therefore: unlock groups fast, make functional groups
  green, then pour all remaining capacity into LTP batches, and recalibrate
  the 50k feasibility against the first real LTP OJ numbers.

Dispatch order (single WSL Codex worker, strictly serial), REVISED AGAIN
2026-06-11 night — the TASK-023 follow-up on the real pre-20250615 images
is iterating LA full runs (v1..v5+) and fixing what the real payload
exposes (socket backpressure, illegal hexdump, timer wall deadline, timer
scan/trylock, taskmap guard, keyring stubs); its v4 run died at lmbench-
glibc 541s with `panic: 'memory allocation of 144 bytes failed'`, which
seeds TASK-030. Full path to "every score-page test point passing":

023-verify(pure verify run closes 023 as risk-accepted) -> 024(glibc
loader chain) -> 030(Phase B memory only; Phase A deferred to dormant
030-A2) -> 025(LTP scoring infra) -> 026(libctest
full) -> 027(LTP sweep + batch #1) -> 028(network) -> 029(perf groups
complete) -> 031(LTP batch #2) -> 032(LTP batch #3 + coverage) ->
033(perf tuning vs baselines) -> 034(final regression gate + submission
endgame) -> 035+(extra LTP batches as ROI allows).
(REORDERED 2026-06-12: TASK-030 promoted ahead of 024 after v3 refuted
the settime hypothesis and unified both open stalls into the force-kill
exit-path defect; 030 Phase A's green LA+RV fulls also close TASK-023.)

lua needs no task (36/36 on the judge). Monitoring: use
`scripts/hermes-progress.sh` (CLI) or `scripts/hermes-progress.sh --watch
30` (auto-refreshing `.hermes/dashboard/progress.html`) instead of asking
Codex for status.
After EVERY accepted task: commit, push to GitLab, and let the user
manually rerun OJ to lock in points and keep the >=8-commit cadence.
EXCEPTION: do not encourage an OJ rerun until TASK-023 is green — a frozen
run burns the judge's full 7200s budget per architecture. Record each OJ
result as a `Post-OJ review` block on the task and a row in
`.hermes/oj-scores.csv`.

Iron rules for all M2+ tasks (inherit from PLAYBOOK + TASK-013..020):
- Ground truth: official image `zhouzhouyi/os-contest:20260510`,
  `--network none`, clean checkout, `RUSTUP_TOOLCHAIN=nightly-2025-01-18`,
  `CARGO_NET_OFFLINE=true`.
- Never panic on untrusted input: a kernel panic in ANY group kills every
  later group on that architecture. ENOSYS beats panic. Watchdogs beat hangs.
- Never fake test output; never weaken harness failure detection.
- Kernel implementation work happens in WSL Codex tasks, not local Mac Codex.
- Do not submit to the judge from automation; the user submits manually.

### TASK-021: Unlock all test groups with watchdogs and ENOSYS hardening

Status: completed
Executor: Hermes/Codex

Goal:
Remove the `basic`-only filter in `initproc.rs` so every discovered
`*_testcode.sh` group runs serially on both architectures, with the safety
mechanics that make this survivable: deterministic group ordering, per-group
watchdog kill, a global shutdown deadline, between-group process cleanup, and
no-panic hardening for unknown/unimplemented syscalls. This task is the gate
that converts every later task into OJ points.

Observed:
- OJ 2026-06-11 returned 408.0: basic full, all other groups 0 because
  `initproc.rs` retains only `group == "basic"`.
- OJ QEMU timeout budget is large (`qemu.timeout: 7200` per architecture),
  but the 408 run finished in ~2.5 minutes total. Unlocked groups (especially
  ltp and the perf groups) can hang or run very long; a single hung command
  without a watchdog would burn the whole budget and lose every later group.

Required investigation:
- Inventory the real test assets: mount/inspect repo-root `sdcard-rv.img` and
  `sdcard-la.img` (and captured starry-next sdcard images if richer) with
  `debugfs`/loop mounts; list every `*_testcode.sh` and the binaries present
  under `/glibc` and `/musl`. Record the inventory in a review packet — later
  tasks plan against it.
- Audit the syscall dispatch path for unknown syscall numbers and for
  `unimplemented!()`/`todo!()`/`expect`/`unwrap` panics reachable from user
  requests; unknown numbers must return `-ENOSYS` (log once per number),
  not panic.
- Verify `kill_all_tasks()` (initproc.rs) is safe as a between-group reaper
  (must not kill initproc itself; must reap daemonized leftovers like
  `iperf3 -s -D`, `netserver`, background `hackbench`).
- Decide group order. Recommended: `basic` first (protect the 408), then
  busybox, lua, libctest, libcbench, iozone, lmbench, cyclictest, iperf,
  netperf, and ltp LAST (biggest time black hole, isolated at the end).
  Within a group, run the glibc copy then the musl copy.
- Watchdog design: per-group wall-clock budget enforced from initproc's wait
  loop (timestamp-based, kill the group's task tree on expiry, print a
  diagnostic line, continue to the next group), plus a global deadline after
  which initproc skips remaining groups and shuts down cleanly. Budgets must
  be tuned from measured per-group runtimes; record the numbers.
- Marker integrity on kill: scripts that print their own START marker but die
  to the watchdog must still get a truthful END marker for their group name
  (group boundary repair only — never any fabricated case output).

Allowed files:
- `kernel/`
- `harness/`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`, `AGENT_LOG.md`, `HANDOFF.md`, `DECISION_LOG.md`
- `docs/`, `review_packets/`

Forbidden:
- Do not submit to the judge.
- Do not fake pass markers, case lines, or test output.
- Do not weaken harness panic/page-fault/prologue-only detection.
- Do not regress basic: the 408-point path is the crown jewel.
- Do not rely on network, warm Cargo cache, global git redirection, or the
  dirty Mutagen-synced WSL worktree.
- Do not make local Mac Codex implement kernel fixes.

Acceptance:
- Official-image `--network none` clean-checkout `make all` produces ELF
  `kernel-rv` and `kernel-la`.
- OJ-shaped runs on both architectures with the judge-like sdcard images:
  - `basic-glibc` and `basic-musl` remain fully green (no regression of any
    of the 32 cases) on both architectures.
  - busybox and lua groups actually execute and emit real per-case lines
    (`testcase busybox <cmd> success|fail`, `testcase lua <script>
    success|fail`); partial fails are fine, silent/empty groups are not.
  - Every discovered group is attempted serially; any hung/over-budget group
    is demonstrably killed by the watchdog and the run continues to the next
    group; after the last group the kernel powers off and QEMU exits 0.
  - Zero kernel panics / `kernel page error` lines anywhere in either
    architecture's full multi-group run.
- A measured per-group wall-clock table for both architectures is recorded in
  a review packet, with the chosen per-group budgets and global deadline.
- Harness is extended to drive the multi-group run (configurable
  `EXPECTED_GROUPS`), still hard-failing on panic/page-fault output, basic
  regression, or marker-only/empty basic groups.
- Changes are committed in WSL. Push if credentials are available; otherwise
  record the publication blocker so Local Codex can publish.

Run:
- `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=900 ./harness/run-rv.sh; TIMEOUT_SECONDS=900 ./harness/run-la.sh'`
- Plus the OJ-shaped full-sdcard multi-group reproduction commands the task
  defines (record them exactly).

Return must include:
- Sdcard asset inventory summary (groups + binaries present per libc dir).
- Diff stat and modified files.
- Group order, per-group budgets, global deadline, and measured runtimes.
- RV and LA multi-group output summaries (per-group: ran / killed / panic).
- ENOSYS audit findings (which syscall numbers user programs actually hit).
- Existing harness results.
- Commit hash and publication status.
- Next-task recommendation with the first failing thing per unlocked group.

Result:
- Removed the `basic`-only filter. Initproc now scans every discovered
  `*_testcode.sh`, sorts groups deterministically, runs `/glibc` before
  `/musl`, and uses a per-group wall-clock watchdog plus 840s global deadline.
- Implemented watchdog marker repair, between-group reaping that skips
  initproc itself, and executor cleanup for already-exited user tasks.
- Unknown syscall numbers now return `-ENOSYS` with one-time logging; final
  full RV/LA logs hit no unknown syscall numbers.
- Harness accepts configurable `EXPECTED_GROUPS`, still fails on panic/page
  fault, protects basic real-case output, and requires real busybox/lua testcase
  result lines.
- Review packet:
  `review_packets/2026-06-11-TASK-021-multigroup-watchdogs.md`.
- Verification passed in the official image with `--network none`:
  required `make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=900
  ./harness/run-rv.sh; TIMEOUT_SECONDS=900 ./harness/run-la.sh`, plus final
  full rich-image multigroup runs for both architectures. A follow-up clean
  archive copy from `HEAD` plus the final TASK-021 patch, with no preexisting
  build outputs and an empty container-local `CARGO_HOME`, also ran
  official-image `make all` with `--network none` and produced ELF `kernel-rv`
  and `kernel-la`. Both full runs attempted all discovered groups,
  watchdog-killed over-budget groups, reached shutdown/QEMU exit 0, and had
  zero panic/page-fault lines.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-021-followup-clean-checkout`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-021-followup-clean-checkout/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-021-followup-clean-checkout/codex.log`
- Summary: Also ran `git status --short`, `git diff --name-status`, `git diff --check`, explicit `git add ...`, `git commit -m "TASK-021 unlock all test groups with watchdogs"`, and `git push origin main`.; Clean archive had no `target/`, `kernel-rv`, `kernel-la`, or `kernel/mount.img` before build. The official image ran with `--network none` and empty container-local `CARGO_HOME`.; TASK-021 follow-up acceptance passed locally. Commit created:; Push failed due missing HTTPS credentials:; The commit is left in the remote WSL worktree on `main`, ahead of `origin/main` by 1.
<!-- HERMES-AUTO-RESULT:END -->

Post-OJ review (2026-06-11, judged commit `5657cca`):
- The unlock WORKS: watchdog lines print, every group is attempted, busybox
  streams successes on both arches, lua is 36/36 green on all four
  platform-runs, libctest musl static streams `Pass!`, libcbench/iozone/
  lmbench musl emit real numbers, iperf musl connects over loopback.
- But the run FROZE mid `ltp-glibc` on LoongArch: garbage LTP Summary, then
  no watchdog kill, no 840s global-deadline shutdown, no poweroff — the
  whole cooperative executor appears wedged, so the judge run burns its
  7200s budget. RV stream was still in libctest-musl at paste cutoff.
- Full symptom catalog, measured per-group seconds, and problem classes
  P0-A..P2-F:
  `review_packets/2026-06-11-TASK-021-oj-multigroup-findings.md`.
- Follow-ups created: TASK-023 (P0 freeze + budgets), TASK-024 (glibc
  loader chain), TASK-025 (LTP scoring infra), TASK-026 (libctest),
  TASK-027 (LTP sweep), TASK-028/029 (network/perf). Do not rerun OJ
  before TASK-023 is green.

### TASK-022: busybox group toward full pass

Status: completed
Executor: Hermes/Codex

Goal:
Make the busybox group pass as many of its 53 scored commands as possible on
all four platform-runs. The script `busybox_testcode.sh` evals each line of
`busybox_cmd.txt` via `busybox sh` and prints `testcase busybox <line>
success|fail` based on the exit status, so this is a syscall-surface task,
not an output-format task.

Observed:
- After TASK-021 unlocks the group, the first run will produce a real
  per-command pass/fail baseline. Expected kernel-side gaps (verify, don't
  assume): procfs content for `ps`/`free`/`uptime`/`dmesg` (klogctl),
  `statfs` for `df`/`du`, RTC device/ioctl for `hwclock`, `utimensat` for
  `touch`, signal delivery for `kill`, pipes for `sort | uniq`, tty ioctls
  for `clear`/`more`.

Required investigation:
- Run the unlocked busybox group on both architectures and both libcs; build
  the per-command failure table (command, errno/symptom, suspected kernel
  gap) BEFORE patching. Then fix the highest-frequency kernel gaps first.
- Check what `/proc` entries ByteOS procfs already serves vs what busybox
  `ps`/`free`/`uptime`/`df` actually read (strace-style via syscall logs).

Allowed files: same as TASK-021.

Forbidden: same as TASK-021 (judge, fakes, harness weakening, regressions,
network, Mac Codex).

Acceptance:
- Official-image build green as usual.
- OJ-shaped runs: `>=45/53` lines print `testcase busybox ... success` on
  each of rv-glibc, rv-musl, la-glibc, la-musl (if a platform is materially
  lower, the exact per-command blockers are recorded).
- basic stays fully green on both architectures; lua/libctest groups still
  execute (no new hangs/panics anywhere in the multi-group run).
- Per-command result table recorded in a review packet.
- Committed in WSL; push or record publication blocker.

Run: same official-image command shape as TASK-021.

Return must include:
- Per-command pass/fail table for all four platform-runs (before vs after).
- Kernel gaps fixed (syscall/procfs/devfs surface) with file references.
- Diff stat, commands, harness results, commit hash, publication status.
- Remaining failing commands with exact blockers.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-022-20260611-134623`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-022-20260611-134623/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-022-20260611-134623/codex.log`
- Summary: RISC-V: PASS basic-glibc,basic-musl,busybox-glibc,busybox-musl,lua-glibc,lua-musl,libctest-glibc,libctest-musl,... markers; LoongArch: PASS basic-glibc,basic-musl,busybox-glibc,busybox-musl,lua-glibc,lua-musl,libctest-glibc,libctest-musl,... markers; Partial acceptance. Build and multi-group harness acceptance passed; basic stayed green and lua/libctest executed. Busybox threshold is met on rv-glibc, rv-musl, and la-musl. la-glibc remains materially lower at 27/55.; Push failed:; Unrelated pre-existing staged workflow edits remain in the worktree/index and were not included in the TASK-022 commit.
<!-- HERMES-AUTO-RESULT:END -->
### TASK-023: Fix the executor freeze, three-layer watchdog, budget profile

Status: blocked
Executor: Hermes/Codex
Priority: P0 — nothing else may be dispatched before this is green. A frozen
run burns the judge's full 7200s per architecture and the user must NOT
resubmit OJ until this task is accepted.

(Original TASK-023 "lua group full green" is CLOSED WITHOUT WORK: the
judged 5657cca OJ stream already shows 36/36 `testcase lua ... success`
across rv/la x glibc/musl. Lua is now a regression guard, not a goal.)

Goal:
Make the multi-group run impossible to freeze. The judged 5657cca run
wedged mid `ltp-glibc` on LoongArch: output stopped after LTP noise and a
garbage Summary, with NO per-group watchdog kill, NO 840s global-deadline
shutdown, and NO poweroff. Then re-size every group budget so scored groups
are not killed mid-stream (this run killed lmbench while it was printing
scored numbers, and gave iperf/netperf 1s).

Observed (full catalog:
`review_packets/2026-06-11-TASK-021-oj-multigroup-findings.md`):
- LA: `#### OS COMP TEST GROUP START ltp-glibc ####` -> many
  `RUN LTP CASE ` / `FAIL LTP CASE  : 139` -> `Summary: passed 1396789332
  failed 1179535700 broken 1313817429` -> silence. No watchdog line ever
  followed. LA had reached ltp at roughly the 500-600s cumulative mark, so
  the 840s global deadline should have fired mid-group; it never did.
- Working hypothesis (verify FIRST, do not assume): some user task drives a
  kernel async path into a loop that never `yield`s/`await`s, so the
  cooperative executor stops scheduling initproc — both watchdog layers die
  with it. A watchdog that shares the executor with its victims is not a
  watchdog.
- Budget misfires measured this run: libctest 30s x2 (killed mid-Pass!
  streak), libcbench-musl 60s, iozone 30s, lmbench 30s (killed while
  emitting scored latency lines), cyclictest-musl 30s, iperf 1s (killed a
  WORKING loopback connection), netperf 1s, unixbench ran 30s x4 total yet
  is NOT on the OJ score page.

Required investigation (in this order):
1. Reproduce the freeze locally: official image, OJ-shaped full multi-group
   run on the LoongArch judge-like sdcard, same group order as 5657cca.
   Record the last RUN line number and identify the wedging LTP case by
   walking `ltp/testcases/bin` in the same order (bisect by skip-prefix if
   needed). RV must be checked too once LA is understood.
2. Classify the freeze mechanism with evidence:
   (a) kernel async loop that never yields (executor starvation),
   (b) watchdog kill that cannot terminate a task blocked in a kernel loop
       that ignores the exit flag,
   (c) ltp group budget simply not enforced,
   (d) something else — document it.
3. Audit EVERY kernel-side wait/retry loop reachable from a syscall (wait4,
   futex, pipe/socket read/write, nanosleep, poll/select/epoll, sem ops,
   tty read) for a guaranteed `yield_now().await` (or equivalent) on every
   iteration, and for honoring the task-killed/exit flag so a watchdog kill
   actually unblocks the loop. Fix all violations found, not just the one
   that froze this run.
4. Make the global deadline structurally independent: it must fire even if
   initproc's async loop is starved — e.g. enforce from the timer interrupt
   path (forced shutdown after deadline) or another mechanism that does not
   depend on cooperative scheduling. Justify the chosen design in the
   review packet.
5. Add a per-task wall-clock limit, configurable per group window:
   ltp 15s/task, libctest 20s/task, busybox+lua 10s/task, iperf/netperf
   30s/task, perf groups (libcbench/iozone/lmbench/cyclictest) 600s/task.
   An over-limit task is killed like SIGKILL (truthful nonzero exit
   propagates to the script's `$?`); the script then continues to the next
   case. This is what stops one hung case from eating a whole group.
6. Re-size the budget profile (profile-A, current phase). Starting table,
   per libc directory, per architecture — tune with measured runs and
   record finals:
   - basic 180, busybox 120, lua 60, libctest(musl) 600,
     libctest(glibc) SKIP (not on the OJ score page — zero score value),
     libcbench 240, iozone 240, lmbench 300, cyclictest 90, iperf 90,
     netperf 90, unixbench SKIP (not on the OJ score page), ltp 1200.
   - SKIP means: do not run the script at all and do not print its markers
     (contest rule: unrun groups simply score nothing). Keep SKIP entries
     in one obvious config list so they can be re-enabled later.
   - Hard constraint: total worst-case wall clock per architecture
     <= 6600s (leave >= 600s headroom under the judge's 7200s).
7. Freeze detection in the harness: fail the run if console output stalls
   for more than 120s before shutdown (this is exactly the OJ symptom and
   must never pass locally again).

Allowed files:
- `kernel/`
- `harness/`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`, `AGENT_LOG.md`, `HANDOFF.md`, `DECISION_LOG.md`
- `docs/`, `review_packets/`

Forbidden:
- Do not submit to the judge.
- Do not fake pass markers, case lines, or test output. The synthetic
  hang/spin probes below live ONLY in local harness images and must never
  touch the judge-facing kernel paths or print scored-looking lines.
- Do not weaken harness panic/page-fault/prologue-only detection.
- Do not regress basic (408), busybox, or lua outputs.
- Do not rely on network, warm Cargo cache, global git redirection, or the
  dirty Mutagen-synced WSL worktree.
- Do not make local Mac Codex implement kernel fixes.

Acceptance:
- Root cause of the 5657cca freeze is written down with evidence (wedging
  case name + mechanism class from step 2).
- Official-image `--network none` clean-checkout `make all` produces ELF
  `kernel-rv` and `kernel-la`.
- Three synthetic abuse probes, injected into a LOCAL-only test image (a
  spin-forever binary, a fork-storm binary, and a kernel-blocking-loop
  trigger if one still exists), each demonstrate: per-task limit kill,
  per-group watchdog kill, and global-deadline shutdown. All three layers
  must be shown firing in logs.
- Full OJ-shaped multi-group runs on BOTH architectures complete end-to-end
  within the profile-A worst-case budget: every non-SKIP group prints
  START and END, ltp walks both libc dirs to completion or truthful budget
  kill, the kernel powers off, QEMU exits 0, zero panic/page-fault lines,
  and zero output stalls > 120s.
- basic stays 32/32 green x4; busybox and lua streams unchanged or better.
- Final budget table + measured per-group seconds recorded in a review
  packet.
- Committed in WSL; push or record the publication blocker.

Result (2026-06-11 WSL Codex):
- Implemented the watchdog/profile changes and harness stall detector.
- Focused local-only synthetic probes passed for per-task, per-group, global
  deadline, and harness stall layers.
- Official-image forced rebuild and basic RV/LA harness passed.
- Blocked from acceptance because available local full images do not contain
  `ltp/testcases/bin`; exact OJ LTP wedging case cannot be identified or
  replayed locally. See
  `review_packets/2026-06-11-TASK-023-watchdog-budget-profile.md`.

Run:
- `docker run --rm --network none -v "$PWD:/workspace" -w /workspace zhouzhouyi/os-contest:20260510 bash -lc 'export RUSTUP_TOOLCHAIN=nightly-2025-01-18 CARGO_NET_OFFLINE=true; make all; file kernel-rv kernel-la; TIMEOUT_SECONDS=1200 ./harness/run-rv.sh; TIMEOUT_SECONDS=1200 ./harness/run-la.sh'`
- Plus the OJ-shaped full-sdcard multi-group reproductions and the three
  synthetic abuse probes (record exact commands).

Return must include:
- Freeze root cause (case + mechanism) and the audit list of fixed kernel
  loops.
- Global-deadline design rationale (why it cannot starve).
- Final budget table and measured per-group seconds, both arches.
- Synthetic probe logs proving all three protection layers.
- Diff stat, harness results, commit hash, publication status.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-023-20260612-212712`
- Status: blocked
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-023-20260612-212712/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-023-20260612-212712/codex.log`
- Summary: Build passed in `zhouzhouyi/os-contest:20260510` with `--network
  none` and produced ELF `kernel-rv`/`kernel-la`. LA full passed survivability
  with zero `HARNESS STALL`, zero panic/page-error, all expected non-skip
  markers present, `ltp-glibc` 102 RUN lines exited, and `ltp-musl` 753 RUN
  lines hit the truthful 900s timeout. RV full failed status 7 after clearing
  basic/busybox/lua and stalling silently in `libctest-musl`
  `entry-static.exe pthread_cancel_points` before any task-watchdog line.
  Classification: new RV-specific survivability failure, not the known
  wait4/syscall-260 killed-task signature. Blocked, not accepted; no
  kernel/harness repair was made, no OJ submission was made, and TASK-024 was
  not dispatched.
<!-- HERMES-AUTO-RESULT:END -->

Follow-up result (2026-06-11 WSL Codex, run `TASK-023-20260611-175312`):
- Real LTP payload found: no.
- Exhaustively searched local-only artifacts requested by the boundary review:
  `.m0-baselines`, `.hermes`, `/home/lenovo/Downloads`, `/home/lenovo`
  sibling workspace copies, `/tmp` task images, `contest_capture`, review/docs,
  and the official image `zhouzhouyi/os-contest:20260510` under
  `--network none`.
- Inspected ext images on repaired temporary copies where needed:
  repo-root `sdcard-rv.img`/`sdcard-la.img`, `kernel/mount.img`,
  `.hermes/task022/focus/la-busybox-glibc.img`,
  `.m0-baselines/ByteOS/mount.img`,
  `.m0-baselines/StarryOS/{make/disk.img,rootfs-loongarch64.img,rootfs-riscv64.img}`,
  `.m0-baselines/starry-next/{.arceos/disk.img,sdcard-loongarch64.img,sdcard-riscv64.img}`,
  `/home/lenovo/oskernel2025-x-task018/*`, `/home/lenovo/oskernel2025-x-task019/*`,
  `/tmp/oskernel-task020/*`, `/tmp/task018-clean/*`,
  `/tmp/task021-inventory/*`, and `/tmp/task023-*`.
- Negative evidence: none of the inspected images had non-empty ext directory
  entries for `/ltp`, `/ltp/testcases/bin`, `/glibc/ltp/testcases/bin`, or
  `/musl/ltp/testcases/bin`; none had `ltp_testcode.sh` by `debugfs stat`.
  Archive scans found no LTP payload. The Docker image has no
  `/coursegrader/testdata/sdcard-*.img.gz`; the only LTP artifact found is
  `contest_capture/raw/github/scripts/ltp/ltp_testcode.sh`, without binaries.
- Blocked: the exact 5657cca LTP wedging case and full profile-A RV/LA LTP
  runs cannot be completed without a true LTP-containing judge-like sdcard or
  rootfs. Do not dispatch TASK-024+ and do not resubmit OJ until that artifact
  is provided and TASK-023 acceptance is completed.

UNBLOCKED (2026-06-11 ~18:45 CST, Claude/Mac per the PLAYBOOK "Mac
downloads, WSL builds/runs" rule). Real LTP payload acquired and staged:
- Source: official `oscomp/testsuits-for-oskernel` GitHub release
  `pre-20250615` ("2025初赛测试用例SD卡镜像") — the upstream of the judge's
  `/coursegrader/testdata/sdcard-*.img.gz` for the pre-2025 testsuite branch
  this contest pins. Closest judge-like artifact obtainable; record any
  observed divergence from real OJ behavior rather than assuming identity.
- Staged on WSL at `/home/lenovo/Downloads/oscomp-sdcard/`:
  - `sdcard-rv.img.xz` 271MB, sha256
    `2b59aee4d26681b2d78a8faa615ac216f723a8ea157544e7867bbc8c77aac087`,
    decompressed `sdcard-rv.img` 4.0G alongside.
  - `sdcard-la.img.xz` 280MB, sha256
    `3cbeae1095d788cd8255e4929bcc6dace96dbe4999b6eaec003ae6fe2cdba42b`,
    decompressed `sdcard-la.img` 4.0G alongside.
- Verified via debugfs on WSL: BOTH images contain
  `/glibc/ltp/testcases/bin` and `/musl/ltp/testcases/bin` (~8.5k directory
  entries each, content dated 2025-06-14), and `/glibc` carries all 12
  `*_testcode.sh` scripts including `ltp_testcode.sh`.
- Handling rules: keep these multi-GB images OUT of git; treat the staged
  copies as read-only masters — copy to /tmp per run and run QEMU against
  the copy; re-verify the .xz sha256 if corruption is suspected.

Follow-up acceptance run (dispatch as `scripts/hermes-run-task.sh TASK-023`;
the f520256 implementation is already merged, so this run is acceptance
plus whatever fixes the real payload exposes):
1. Stage per-run copies of both masters into /tmp; never modify the
   masters in `/home/lenovo/Downloads/oscomp-sdcard/`.
2. Hunt the 5657cca wedge with the REAL ltp payload: run the OJ-shaped
   multi-group profile-A on LoongArch FIRST (the arch that froze on OJ),
   then RISC-V. With the merged protections the run must NOT freeze; from
   the per-task/per-group kill logs, identify and record the case(s) that
   would have wedged 5657cca (the top watchdog offenders), and confirm via
   targeted re-runs of those specific cases that the kernel now survives
   them. If a freeze STILL reproduces, that is the P0 finding: capture the
   last RUN line + case name, fix the kernel loop it exposes, re-run.
3. Budget math with real numbers: each libc bin dir holds ~8.5k entries —
   at the current ltp budget the sweep WILL truncate. Measure real
   cases/second (fail-fast ENOSYS cases are sub-second; hangs cost the
   per-task limit), compute expected coverage, then either accept
   truncation (record the alphabetical truncation point and counts) or
   rebalance profile-A within the <=6600s/arch hard cap. Record the final
   table in the review packet.
4. Full original acceptance on the REAL images, both architectures: every
   non-SKIP group prints START and END, zero freezes, zero output stalls
   >120s, zero panic/page-fault lines, kernel powers off, QEMU exits 0;
   basic stays 32/32 x4; busybox/lua streams not regressed; harness stall
   detector passes; ltp RUN-line counts per libc/arch recorded.
5. Update HANDOFF/queue state, commit, push (or record the publication
   blocker). Only after this run is green: dispatch TASK-024 and lift the
   OJ resubmission block.

CLOSURE RULE (binding, added 2026-06-12 10:20 CST by user decision):
The follow-up run had iterated ~15 LA full rounds (v1..v7 + final series
through final-v6) with no total deadline — the remaining failures are
group-CONTENT issues (LTP exit-139 storms, hostile-case /dev/null damage),
which are TASK-024/025/030 scope, NOT survivability. Full binding text in
`.hermes/task023-closure-directive.md`. Summary:
- TASK-023 is judged on SURVIVABILITY ONLY (no freeze/stall/panic, all
  non-SKIP groups marked, clean poweroff, basic/busybox/lua intact) — not
  on group content passing.
- `la-full-final-v6` is the last LA repair round; if LA survives, run ONE
  RV full (one RV-only fix + retry allowed); a NEW freeze/stall/panic
  earns at most one targeted fix + one v7; content-only failures close
  immediately.
- Hard wall: closure output by 2026-06-12 14:00 CST.
- Closure = COMMIT all accumulated fixes first, then
  `review_packets/2026-06-12-TASK-023-closure.md` (round history,
  survivability verdicts, budget table, LTP counts, blocker routing to
  024/025/026/027/030), then queue/HANDOFF updates. Partial acceptance
  (`survivability accepted, content blockers routed`) is an allowed
  terminal state.
- New follow-up scope discovered en route, routed onward: devfs hardening
  (/dev/null|zero|urandom must survive hostile LTP unlink/recreate) ->
  TASK-025; LTP case names now print real names with `: 0` passes
  observed in final-v5/v6 — record counts in the closure packet.

Closure / stale-run resume result (2026-06-12 WSL Codex, after
`TASK-023-20260612-141337`):
- Preserved and committed the dirty candidate fixes:
  `8bba9d1 TASK-023 lighten exited task purge` and
  `5f09a30 TASK-023 avoid scheduler-wide exited purge`, on top of
  `0e984f3 TASK-023 drain exited cyclictest tasks`.
- Official-image `--network none` forced rebuild passed:
  `make -B all; file kernel-rv kernel-la` produced RISC-V and LoongArch ELF
  kernels.
- Focused LA pair gate on fresh `/tmp` copies of the real staged LA image
  failed twice:
  - `/tmp/task023-real-logs/la-cyclictest-pair-8bba9d1.log`
  - `/tmp/task023-real-logs/la-cyclictest-pair-5f09a30.log`
- Both logs: `cyclictest-glibc` printed START+END and timed out truthfully at
  90s; `cyclictest-musl` printed START, reached hackbench, logged 92
  timer-side task kills including parent shell `task 6 syscall 260` (`wait4`),
  then produced no END marker and the harness failed with
  `HARNESS STALL: no console output for 120s` / status 7.
- Per the narrow resume rule, no LA full or RV full validation was run because
  the focused LA pair gate did not pass. No broad repair loop was restarted,
  no TASK-024 work was started, and no OJ submission was made.
- Closure packet:
  `review_packets/2026-06-12-TASK-023-closure.md`.
- Acceptance status: blocked, not accepted. OJ resubmission remains blocked;
  do not dispatch TASK-024+ until the user decides whether to continue
  TASK-023 repair or relax the closure rule.

USER DECISION (2026-06-12 ~16:50 CST): close by ROUTING AROUND, not by
repairing. The stall root cause — a force-killed task blocked in a kernel
wait future (task 6, syscall 260/wait4) never completes its exit path, so
initproc waits forever — is structural executor work and moves to
TASK-030 (killed-task exit-path completeness). TASK-023's final closure
run is dispatched with the binding instruction file
`.hermes/task023-final-closure-run.md`: move the cyclictest group to the
END of the group order (after ltp), SKIP `cyclictest-musl` in profile-A
(keep `cyclictest-glibc` — it prints START+END truthfully), make NO other
kernel change, then run ONE LA full + ONE RV full (first RV full ever;
one RV-only fix + one RV rerun allowed) against the survivability bar
only, then close as
`completed (partial: cyclictest-musl skipped; stall routed to TASK-030)`
or record evidence and stop. Hard wall: 3 hours. The five repair commits
(800cd49..c62f8de) are already pushed to GitLab `main` by local Claude.

FINAL CLOSURE RUN RESULT (2026-06-12 WSL Codex): blocked, not accepted.
Applied only the allowed config-level route-around: moved `cyclictest` after
`ltp` and added `cyclictest-musl` to the profile-A skip list. Official-image
`--network none` rebuild passed and produced ELF `kernel-rv`/`kernel-la`.
LA full on a fresh `/tmp` copy of the real staged LA image did not freeze or
stall: `HARNESS STALL` count 0, panic/page-error count 0, `ltp-glibc` printed
START+END after 102 named RUN lines, and `ltp-musl` printed START+END after
753 named RUN lines plus truthful 900s timeout. The run still failed harness
status 5 because `cyclictest-glibc` could not be launched after LTP:
`unknown command: busybox sh /glibc/cyclictest_testcode.sh` /
`test script /glibc/cyclictest_testcode.sh could not be run`. Per the binding
failure rule, no RV full was run, no fourth kernel repair was attempted, and
OJ resubmission remains blocked. Evidence:
`/tmp/task023-final-logs/la-full-final-closure.log` and
`review_packets/2026-06-12-TASK-023-closure.md`.

USER DECISION v2 (2026-06-12 ~17:55 CST): the v1 red was self-inflicted —
cyclictest-glibc placed AFTER ltp was damaged by ~753 hostile LTP cases
running on the shared writable sdcard before it. Resolution: SKIP the
ENTIRE cyclictest group (zero score cost — cyclictest scored 0 on the
judge anyway; unrun groups are not scored), keep ltp as the LAST group,
and adopt the standing rule "NOTHING is ever scheduled after ltp". The
post-LTP sibling-file damage is routed to TASK-025 (rootfs/devfs
hardening). Survivability is otherwise PROVEN by the v1 LA full (zero
stalls, zero panics, both LTP groups complete with named cases). Final
closure run v2 dispatched with binding file
`.hermes/task023-final-closure-run-v2.md`: skip-all-cyclictest config
change only, one LA full + first-ever RV full (one RV-only fix + one
rerun allowed), 2h hard wall, then close as
`completed (partial: cyclictest skipped; musl stall -> TASK-030; post-LTP
damage -> TASK-025)` or evidence-and-stop.

FINAL CLOSURE RUN v2 RESULT (2026-06-12 WSL Codex): blocked, not accepted.
Applied only the allowed config-level route-around: skipped the entire
cyclictest group and restored `ltp` as the final group in `GROUP_ORDER`.
Official-image `--network none` forced rebuild passed and produced ELF
`kernel-rv`/`kernel-la`. LA full on a fresh `/tmp` copy of the real staged
LA image failed the harness stall gate in `ltp-glibc`: after 164 named RUN
lines, case `clock_settime03` logged
`kernel watchdog: task 18443 syscall 260 exceeded wall-clock limit; killed
with SIGKILL semantics`, then no console output for 120s. Harness exited
status 7 with `HARNESS STALL: no console output for 120s`. Panic/page-error
matches: 0. Per the binding failure rule, no RV full was run, no kernel
repair was attempted, TASK-024 was not started, and OJ resubmission remains
blocked. Evidence: `/tmp/task023-final-v2-logs/la-full-v2.log` and
`review_packets/2026-06-12-TASK-023-closure.md`.

USER DECISION v3 (2026-06-12 ~19:30 CST): the v2 stall is a NEW error
class — `clock_settime03` REALLY SETS the system clock, and the failure
chain (`task 18443 syscall 260 exceeded wall-clock limit` mass-kill, then
120s silence) matches kernel-internal timing reading a settime-movable
clock: time set forward => mass mis-kills; time set backward => every
deadline lands in the far future and never fires (on the judge this
burns the full 7200s — OJ-critical). One targeted repair round is
authorized under the 2-strikes rule via binding file
`.hermes/task023-final-closure-run-v3.md`: diagnose first (45min gate on
the clock_settime family), then ONE bounded fix (preferred: the
time-setting syscall family stops mutating the kernel time base, EPERM
honest-fail; or a few-line monotonic+offset split), audit
watchdog/limit/deadline clock sources, then settime gate -> cyclictest
pair gate -> LA full -> first RV full, 4h hard wall. A stall at the SAME
case again, or at a DIFFERENT case, both mean STOP and close blocked
(third error class = TASK-030 systemic work). Full settime semantics
(proper monotonic+offset) is routed to TASK-029/030 as follow-up.

FINAL RULING (2026-06-12 ~20:30 CST, after v3 closed blocked
compliantly): the v3 diagnosis gate REFUTED the settime hypothesis —
clock_settime01/02/03 all return ENOSYS and the focused gate ran clean
(START+END, zero kills, zero stalls). Therefore the v2 ltp-glibc stall
and the cyclictest-musl stall share ONE root cause: force-killed-task
exit-path incompleteness (wait4 victims task 6 and task 18443). TASK-023
stops carrying this: TASK-030 is PROMOTED ahead of TASK-024 with Phase A
= force-kill completeness, whose green LA+RV fulls double as TASK-023's
final acceptance. TASK-023 stays `blocked` until TASK-030 Phase A closes
it. Separately, the user may choose an interim OJ submission on the
current main (basic+busybox+lua+libctest gains are locked in, ltp prints
hundreds of named cases, the timer-interrupt global deadline guarantees
shutdown even through a stall — worst case is burned time, not a lost
run); that is a user click, not an automation step.

RISK-ACCEPTANCE RULING (2026-06-12 ~21:25 CST, after TASK-030 Phase A
failed twice on the same class and the sentinel stopped iteration 3):
the force-kill exit-path defect is now FIVE attempts deep (three
perimeter fixes in TASK-023, two bounded Phase A iterations in
TASK-030) and stops gating the queue. It is downgraded to a KNOWN RISK
carried with three mitigations already in main: (1) cyclictest — the
strongest trigger — is fully SKIPped; (2) ltp is the last group, so a
stall can only truncate the ltp tail, never lose other groups; (3) the
timer-interrupt global deadline guarantees shutdown and preserves all
printed output. The mid-repair WIP (289a927) is REVERTED from main
(known-good kernel restored, tag `known-good-20260612`); the WIP stays
in history for the 030-A2 opportunity card. TASK-023 closes as
`completed (risk-accepted)` as soon as a pure VERIFY run (no repair
authority) confirms the known-good kernel on BOTH architectures: one LA
full + the first-ever RV full, survivability bar, binding file
`.hermes/task023-verify-run.md`. Any failure in verify = evidence +
escalate (the OJ-submission bet is then the user's call); verify green =
023 completed, OJ resubmission UNBLOCKED, TASK-024 next.

Post-OJ review (2026-06-12 22:03, judged 0fad45e known-good kernel):
**Accepted, total 712.2** (+304 over 408). basic 408 full; lua 36 full;
busybox 106 (rv-glibc 53/55 near-full; la-glibc 21, rv-musl 22, la-musl
10 — the entire file-write command chain fails off-host while clean
locally); libctest 43 (both arches frozen at the pthread_cancel family,
zeroing ~80 known-passing later cases per arch; rv dynamic all 0 while
la dynamic has 15); lmbench la 42.1+42.9 with many >1x-baseline ratios
(rv 0 — never reached); iozone musl-la 21; libcbench la 13.2; ltp 0 but
the table materialized (la-glibc printed 17 cases then stalled; rv `-`
everywhere = never reached). Verdict: the force-kill/wait silence defect
killed the WHOLE RV pipeline after libctest and froze libctest on both
arches — its real price is ~300-400 points, so the risk-acceptance
premise ("only truncates the ltp tail") is REFUTED by evidence.
TASK-030-A2 is ACTIVATED as the single highest-value task
(`.hermes/task030-a2-activate.md`: strategy ladder S1 minimal-visible-
death -> S2 kill-children-first; gates G1 libctest pair (the new light
reproducer from the VERIFY red) -> G2 cyclictest pair -> G3 LA+RV fulls
which also close TASK-023). TASK-024's scope grows: busybox file-write
failure matrix (suspects: judge QEMU 9.2.1 vs local 10.0.2, image
state, prior-group side effects), netperf GLIBC_PRIVATE, iozone-glibc
silence — note lmbench-glibc la already scores 42, so the loader chain
is partially healthy.

FINAL CLOSURE RUN v3 RESULT (2026-06-12 WSL Codex): blocked, not accepted.
The diagnosis gate did not confirm the authorized settime-moving-clock
hypothesis, so no kernel repair was made. On a disposable fresh LA image copy
pruned to only `clock_settime01`, `clock_settime02`, and `clock_settime03`, the
official-image focused run completed cleanly: all three cases returned
`ENOSYS`, `ltp-glibc` printed START+END, QEMU exited 0, watchdog kill lines 0,
and `HARNESS STALL` lines 0. Audit found no implemented `clock_settime`,
`settimeofday`, `adjtimex`, or `clock_adjtime` path mutating kernel time.
Per the v3 STOP rule, no cyclictest pair gate, LA full, or RV full was run.
The v2 full-run stall remains routed to TASK-030 killed-task exit-path
completeness. Evidence:
`/tmp/task023-v3-diag/la-clock-settime-before.log` and
`review_packets/2026-06-12-TASK-023-closure.md`.

PURE VERIFY RUN RESULT (2026-06-12 WSL Codex): blocked, not accepted. No repair
authority was used and no kernel code was changed. Because the main WSL checkout
had pre-existing dirty user/Claude changes, verification ran from clean detached
worktree `/tmp/task023-verify-src` at `3e14f6b`, which contains the required
revert `a11a69f` / tag `known-good-20260612`. Official-image `--network none`
forced rebuild passed and produced ELF `kernel-rv`/`kernel-la`.

LA full on a fresh `/tmp` copy of the real staged LA image passed the
survivability bar: zero `HARNESS STALL`, zero panic/page-error matches, all
expected non-SKIP groups START+END, `ltp-glibc` 102 named RUN lines,
`ltp-musl` 753 named RUN lines plus truthful 900s timeout, and harness PASS.
RV full on a fresh `/tmp` copy of the real staged RV image failed status 7 in
`libctest-musl`: after clearing basic/busybox/lua and printing passes through
`entry-static.exe memstream`, it printed
`========== START entry-static.exe pthread_cancel_points ==========` and then
`HARNESS STALL: no console output for 120s`. No panic/page-error lines and no
preceding `kernel watchdog:` line were present. Classification: new RV-specific
survivability failure, not the known wait4/syscall-260 killed-task signature.
OJ resubmission remains blocked, TASK-024 was not started, and follow-up is a
user scope decision. Evidence logs:
`/tmp/task023-verify-logs/{rebuild.log,la-full.log,rv-full.log,rv-full.status}`
and `review_packets/2026-06-12-TASK-023-closure.md`.

### TASK-024: Fix the glibc dynamic-loader chain (musl is healthy)

Status: parked
Executor: Hermes/Codex
Priority: P1 — half of every group's score is glibc; today glibc dynamic
binaries beyond basic/busybox/lua are dead.

Goal:
Make /glibc dynamic executables load and run as reliably as /musl ones.
The judged 5657cca run shows a systematic glibc-only failure pattern while
the same groups under /musl work.

Observed (exact lines in the findings packet):
- netperf-glibc: `./netserver: ./lib/libm.so.6: version GLIBC_PRIVATE not
  found (required by ./lib/libm.so.6)` — the loaded libc.so.6 does not
  match libm.so.6: classic mixed-library-directory / wrong-search-order
  symptom.
- libcbench-glibc: group START->END in 0s, exit code 0, ZERO output from
  `./libc-bench` — silent exec/loader death, shell still returns 0.
- iozone-glibc: only the script's `./busybox echo` lines appear; the iozone
  binary itself prints nothing (musl iozone prints a full table in the
  same window).
- ltp-glibc: dense `FAIL LTP CASE  : 139` (128+SIGSEGV) — dynamic binaries
  crashing at/near load.
- Contrast: basic-glibc (dynamic, fixed by TASK-020), busybox-glibc and
  lua-glibc all pass — so the breakage is in the longer dependency chains
  (libm, libpthread, librt...) and/or search-path ordering, not in
  PT_INTERP resolution per se.
- NEW EVIDENCE from TASK-022 (2026-06-11): busybox thresholds were met on
  rv-glibc, rv-musl, and la-musl, but la-glibc sits at 27/55 — the
  remaining failures cluster on LoongArch+glibc, consistent with the same
  loader-chain family. Fold that residue into this task: after the chain
  fix, re-run busybox la-glibc and record the new count (target >=45/55).
- Also fold in any glibc-side findings the TASK-023 real-image runs logged
  (check `/tmp/task023-real-logs/*.log` and the TASK-023 review packet for
  glibc loader errors before starting fresh).

Required investigation (in this order):
1. On the judge-like sdcard, inventory /glibc/lib: which loader
   (ld-linux-*.so), which libc.so.6/libm.so.6/libpthread.so.0, plus any
   symlink layout. Same for /musl/lib. Record it.
2. Trace exactly which files the loader opens for a failing binary
   (netserver or libc-bench) via kernel openat/exec logging on both
   arches: confirm whether libc.so.6 is being taken from a DIFFERENT
   directory than libm.so.6 (e.g. one from /lib or /musl/lib or a stale
   LD_LIBRARY_PATH entry, one from /glibc/lib).
3. Audit what TASK-020 injects: LD_LIBRARY_PATH contents and order,
   PT_INTERP fallback list, and any default search paths the kernel
   fabricates. The invariant to enforce: a /glibc program must resolve its
   loader AND every DT_NEEDED library from /glibc's tree first, and must
   never see /musl paths (and vice versa).
4. Explain libcbench-glibc's silent 0s exit: did execve fail (which errno),
   did the loader die before any write, or was stdout lost? Fix or document
   precisely.
5. Re-run ltp-glibc head (first ~100 bin entries) and compare the 139 rate
   before/after.

Allowed files / Forbidden: same as TASK-023 (plus: do not break the musl
chain — musl group outputs are the regression baseline).

Acceptance:
- Loader-chain invariant implemented and demonstrated: for a /glibc
  binary, logged opens show loader + libc + libm + libpthread all from
  /glibc's tree, no cross-tree mixing, both architectures.
- netperf-glibc: no GLIBC_PRIVATE error; netserver starts (transfer
  results may still fail — that is TASK-028's job).
- libcbench-glibc: `./libc-bench` prints at least its first
  `b_malloc_sparse` result block on both arches.
- iozone-glibc: the binary prints its banner/table like musl does.
- ltp-glibc sample (first 100 bin entries): exit-139 count reduced by at
  least half; record before/after counts.
- No musl regressions anywhere; basic/busybox/lua stay green.
- Build green; committed; push or record blocker.

Run: same official-image shape as TASK-023 plus OJ-shaped reproductions.

Return must include: /glibc/lib + /musl/lib inventory, the traced open
sequences before/after, the injected-search-path diff, per-symptom
before/after evidence, diff stat, commit hash, publication status.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-024-20260613-122234`
- Status: blocked
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-024-20260613-122234/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-024-20260613-122234/codex.log`
- Summary: // push stack
<!-- HERMES-AUTO-RESULT:END -->
### TASK-025: LTP scoring infrastructure (case names, /proc, /tmp)

Status: completed
Executor: Hermes/Codex
Priority: P1.5 — without this, even PASSING ltp cases score zero because
the judge cannot attribute them to a case name.

Goal:
Make every LTP RUN/FAIL line carry its real case name, and give LTP's own
harness library the kernel surface it demands before running any test
logic (/proc/meminfo fields, a writable /tmp, /proc/self/*).

Observed:
- Every ltp line printed `RUN LTP CASE ` and `FAIL LTP CASE  : <ret>` with
  an EMPTY name. The judge script does
  `echo "RUN LTP CASE $(basename "$file")"`, so the
  `$(basename ...)` command substitution returns empty on our kernel.
- `tst_memutils.c:93: TBROK: Expected 1 conversions got 0 FILE
  '/proc/meminfo'` — LTP's tst_ harness parses specific meminfo lines and
  aborts the case (exit 2) when absent; this poisons MANY cases before
  their real logic runs.
- fwscanf (libctest, and LTP tmpdir cases): `write: No such file or
  directory ... failed to make temp file` — no usable `/tmp`.
- `tst_kconfig.c: TBROK: Cannot parse kernel .config` — cases needing
  /proc/config.gz; treat as acceptable loss unless cheap.

Required investigation (in this order):
1. Root-cause the empty `$(basename ...)` with a minimal local repro:
   run `busybox sh -c 'echo X$(basename /a/b)X'` on the judge sdcard
   busybox. Test the candidates in order:
   (a) busybox standalone-shell applet dispatch needs `/proc/self/exe`
       to re-exec itself — does our procfs provide it?
   (b) bare `basename` PATH lookup fails on the sdcard (no /bin, PATH
       unset/wrong in the kernel-built initial environment);
   (c) a pipe/command-substitution read defect in the kernel (less likely:
       busybox `sort | uniq` already passes).
   Fix the real one kernel-side. Legitimate moves: provide
   `/proc/self/exe`; have the kernel prepare rootfs `/bin` symlinks to the
   group-local busybox and export a sane default PATH in the initial
   environment. NEVER edit judge scripts or sdcard test content.
2. Bring `/proc/meminfo` to Linux shape with at least: MemTotal, MemFree,
   MemAvailable, Buffers, Cached, SwapTotal, SwapFree (kB units, Linux
   formatting). Verify with the exact LTP parser expectation (tst_memutils
   reads MemAvailable). Spot-run an affected LTP case to show TBROK gone.
3. Guarantee a writable `/tmp` (ramfs/tmpfs mount at boot). Verify
   musl libctest `fwscanf` flips to Pass and LTP tst_tmpdir cases get past
   temp-dir creation.
4. Health-check the other tst_ library reads our run already hit:
   /proc/self/stat, /proc/self/statm, /proc/uptime, /proc/version,
   /dev/null, /dev/zero, /dev/urandom. Fix cheap gaps; list expensive ones.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- Local OJ-shaped ltp run (first 200 bin entries per libc, both arches):
  100% of RUN/FAIL lines carry a non-empty case name.
- An LTP case that previously TBROKed on meminfo now gets past
  tst_memutils (named case, before/after logs).
- musl libctest fwscanf: Pass on both arches.
- /tmp survives across cases within a group and is cleaned between groups.
- basic/busybox/lua/libctest streams not regressed.
- Build green; committed; push or record blocker.

Run: same official-image shape as TASK-023 plus the minimal busybox
command-substitution repro and ltp head-sample reproductions.

Return must include: the proven root cause for the empty name (which
candidate), procfs/devfs/rootfs surface added, before/after ltp head-sample
logs, diff stat, commit hash, publication status.

<!-- HERMES-AUTO-RESULT:START -->
Result:
- Hermes run: `TASK-025-20260613-132448`
- Status: completed
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-025-20260613-132448/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-025-20260613-132448/codex.log`
- Summary: Root cause was bare `basename` PATH lookup failure. Added `/bin` busybox applet links, `/proc/self/{exe,stat,statm}`, `/proc/version`, regular `/proc/meminfo`, bounded symlink resolution, and `/tmp` cleanup. Verified fwscanf RV/LA PASS and basic RV/LA regression PASS. Focused LTP no longer has empty case names or old meminfo TBROK; the exact 200-entry sweep was partial because trimmed samples did not fully enumerate. Commit `9c39a60` pushed to `origin/main` and `wip/TASK-025`; OJ remains HOLD because current main still contains unverified TASK-024 loader WIP.
<!-- HERMES-AUTO-RESULT:END -->
### TASK-026: libctest full sweep — kill the hangs, lift the pass counts

Status: pending
Executor: Hermes/Codex

Goal:
With budgets fixed (023) and the loader fixed (024), run the full musl
libctest static + dynamic suites and convert the dominant failure clusters
into passes. This builds the thread/signal foundations LTP reuses.

Observed (5657cca run):
- musl static streamed Pass! through ~14 cases then hit
  pthread_cancel_points: `pthread_cancel(td) failed: Function not
  implemented` repeated, then pthread_cancel HUNG (join on a never-
  canceled thread) until the 30s group kill. Cancel needs the tgkill/tkill
  + signal delivery path musl uses internally.
- glibc-static cases inside libctest-glibc also showed real failures
  (clocale_mbfuncs, fnmatch, fscanf, fwscanf, mbc) — but libctest-glibc is
  NOT scored on the OJ page; keep it SKIPped and spend nothing there.
- fwscanf should already flip with TASK-025's /tmp.

Required work:
1. Baseline: full run-static.sh + run-dynamic.sh on musl-rv and musl-la
   with per-task limits active; collect the complete per-case Pass/FAIL
   table from runtest output.
2. Fix clusters in ROI order; expected leaders:
   - pthread cancel family: implement tkill/tgkill signal delivery to a
     specific thread + whatever musl's cancellation signal (SIGCANCEL=33)
     needs; pthread_cancel, pthread_cancel_points, pthread_cancel_sem_wait,
     pthread_exit_cancel.
   - remaining futex ops surface (requeue, PI-less variants musl uses),
     sem_init/sem_timedwait paths.
   - sigaltstack/rt_sig* gaps any signal-shaped cases hit.
   - socket case needs AF_UNIX basics (check cost; defer if heavy).
3. Re-run; produce before/after tables.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- Full musl static+dynamic sweeps complete on both arches with zero group
  watchdog kills (per-task limits may truthfully kill individual hangs).
- Pass counts: musl-rv static >= 85/110 and dynamic >= 65/110;
  musl-la static >= 75/110 and dynamic >= 55/110. If a bar is missed,
  the exact per-case blockers are listed.
- pthread_cancel and pthread_cancel_points specifically pass on musl-rv.
- No regressions: basic 408 set, busybox, lua, and TASK-025's ltp head
  sample keep their results.
- Build green; committed; push or record blocker.

Run: same official-image shape as TASK-023.

Return must include: full before/after per-case tables (both arches,
static+dynamic), clusters fixed with syscall references, diff stat,
harness results, commit hash, publication status.

## M3 Queue — LTP Score Ramp (TASK-027, then rolling TASK-030+)

LTP remains the only pool big enough for 50k. Prerequisites now exist:
023 (no freeze, per-task limits, ltp budget), 024 (glibc loader), 025
(case names + /proc + /tmp). The scoring key is the printed
`FAIL LTP CASE <name> : <ret>` line — the kernel's job is to make ret be 0
for real, for as many named cases as possible, within the ltp budget
window.

### TASK-027: LTP full sweep baseline + failure clusters + batch #1 fixes

Status: completed
Executor: Hermes/Codex

Goal:
Produce the first complete, named, frozen-free LTP sweep on all four
platform-runs; build the failure-cluster table; implement the top clusters
that unblock the most cases per unit of work.

Required work:
1. Inventory: count `ltp/testcases/bin` entries on the judge-like sdcards
   (record the real number and the alphabetical order the script uses).
2. Sweep musl-rv first: full walk within the ltp budget, per-task limit
   15s. Record: total cases attempted, `: 0` count, exit-code histogram
   (139/2/1/124-style buckets), wall-clock, and whether the budget
   truncated the walk (record the truncation point — budget vs case count
   math feeds profile tuning).
3. Repeat for la-musl, rv-glibc, la-glibc.
4. Cluster the non-zero exits by first-failing syscall/surface (use
   kernel-side syscall logging on a sample): expected clusters include
   credential/uid/gid, rlimit/prlimit, prctl, sysinfo, clock/timer family,
   sched_* getters, statfs/xattr graceful errors, /dev/shm + tmpfs,
   waitid/wait4 semantics, pipe2/dup3 flags.
5. Implement the top clusters (target: the cheapest set projected to flip
   >= 100 musl-rv cases), then re-sweep.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- All four platform-runs complete their sweep (or truthful budget
  truncation) with zero freezes, zero panics, named cases throughout.
- Baseline AND post-fix `: 0` counts recorded for all four platform-runs;
  musl-rv improves by >= +100 cases or 2x baseline, whichever is smaller.
- Updated cluster table (cluster -> example cases -> kernel gap ->
  estimated remaining yield) recorded for the next batch.
- No regressions in basic/busybox/lua/libctest.
- Build green; committed; push or record blocker.

Run: same official-image shape as TASK-023.

Return must include: case count + sweep times, exit-code histograms, the
cluster table, before/after pass counts per platform-run, diff stat,
commit hash, publication status.

## M4 Queue — Network and Performance Groups (TASK-028..029)

### TASK-028: iperf + netperf over loopback to scored results

Status: parked
Executor: Hermes/Codex

Goal:
Convert the now-proven loopback path into scored iperf/netperf results.
The 5657cca run showed iperf-musl CONNECTING
(`[ 6] local 10.0.2.15 port 20000 connected to 127.0.0.1 port 5001`)
before the 1s budget killed it — the stack is closer than expected.

Observed blockers from 5657cca:
- iperf3 `-D`: `unable to become a daemon: No such device` (glibc side) —
  daemon() = fork -> setsid -> open /dev/null -> dup2; find which step
  returns ENODEV and fix (devfs /dev/null ioctl/open path or setsid).
- netperf-glibc: GLIBC_PRIVATE loader error — fixed by TASK-024;
  netperf-musl: netserver started, client never ran (budget).
- Budgets now 90s per libc (TASK-023 profile).

Required work:
1. With profile-A budgets, run both groups end-to-end on both arches/libcs;
   capture per-subtest results.
2. Fix the daemonization path (ENODEV source), `&` background + `$!` pid
   bookkeeping, and `kill` delivery for server teardown (cyclictest showed
   `can't kill pid 415: No such process` — same bookkeeping family).
3. Work the subtest matrix in order: BASIC_TCP, BASIC_UDP, RR pairs,
   PARALLEL (-P 5 needs multiple concurrent sockets), REVERSE (-R).
4. Socket-surface gaps go in a table (setsockopt names, poll readiness,
   shutdown semantics) with fixes or precise deferrals.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- iperf: >= 4/6 subtests print `end: success` per libc on both arches.
- netperf: >= 3/5 subtests print `end: success` per libc on both arches.
- Any missed subtest has its protocol-level blocker named (not "timeout").
- Between-group reaper still clears servers; shutdown still clean.
- No regressions; build green; committed; push or record blocker.

Run: same official-image shape as TASK-023.

Return must include: per-subtest result matrix (before/after), gaps fixed,
diff stat, harness results, commit hash, publication status.

### TASK-surface: independent small kernel-surface gaps

Status: pending
Executor: Hermes/Codex

Goal:
Handle the small, independent kernel-surface fixes described in
`.hermes/task-surface-gaps.md`: iperf daemon ENODEV, cyclictest CPU-affinity
surface, and shell `$!` pid bookkeeping.

Acceptance:
- `make -B all` passes in the official image.
- basic-4 non-regression passes.
- Each attempted gap has a focused repro showing fixed or a parked blocker
  after two failures.
- WIP goes to `wip/TASK-surface`; main only after basic-4 passes.

Run / Return:
Use `.hermes/task-surface-gaps.md` as the binding packet. Return focused repro
evidence, diff stat, commit hash, publication status, and any parked gap.

### TASK-029: Performance groups run to completion with real numbers

Status: parked
Executor: Hermes/Codex

Goal:
iozone, lmbench, libcbench, cyclictest complete START->END within their
profile budgets on both arches and libcs, emitting every parseable
measurement line they can (baseline-relative scoring starts paying on any
honest number).

Observed stuck points from 5657cca (musl side — glibc gated on TASK-024):
- libcbench: hang at `b_malloc_thread_stress` after 6 good results —
  futex/thread pressure.
- iozone: `-a` single-process test printed a full table; `-t 4`
  multi-process throughput hung — fork + shared-file concurrency.
- lmbench: 9 latency lines printed, then hang around `lat_sig prot` /
  `lat_pipe` / `lat_proc fork` (script order) — identify the exact first
  hanging item and fix down the list (lat_sig prot needs SIGSEGV-handler
  semantics; lat_proc needs fast fork/exec; lat_ctx needs pipe
  ping-pong scheduling).
- cyclictest musl: `request to allocate mask for invalid number: Invalid
  argument` — CPU affinity surface (sched_getaffinity/sched_setaffinity
  and-or /sys/devices/system/cpu/online); plus background hackbench
  starved the shell (scheduler fairness under ~400 tasks) and `kill -2 $!`
  hit `No such process` (pid bookkeeping, shared with TASK-028).
- GATING NOTE (2026-06-12): since the TASK-023 closure, cyclictest runs
  LAST in group order and `cyclictest-musl` is SKIPped in profile-A
  because of the killed-task exit-path stall. Re-enable cyclictest-musl
  in THIS task only after TASK-030 lands the force-kill completeness
  fix; the TASK-023 pair-gate command is the regression test to clear
  first.
- Per-task limits from TASK-023 are set to 600s for these groups — real
  fixes, not limit-kills, are the goal here.
- PROGRESS UPDATE from the TASK-023 real-image runs (v5, 2026-06-11
  night): iozone-glibc completes within a 180s budget and iozone-musl in
  122s; lmbench-glibc runs past 361s emitting real numbers (fork+/bin/sh
  171ms vs 920ms baseline — better than baseline). Re-baseline this card's
  scope against the final TASK-023 packet before starting.
- MEASUREMENT-VALIDITY bug observed in v5: `Pagefaults on /var/tmp/XXX:
  -0.0176 microseconds` — a NEGATIVE latency means our clock can go
  backwards or lacks resolution between samples. Negative/zero metrics
  will be scored as garbage. Add a monotonicity guarantee
  (clock_gettime/gettimeofday never regress, sufficient resolution) and
  re-verify every lmbench line is positive and sane.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- Each of the four groups completes START->END with NO group watchdog kill
  on both arches and both libcs.
- All emitted measurements are positive and physically plausible (no
  negative latencies, no zero bandwidths from timer artifacts).
- Measurement coverage: iozone all 7 script invocations print tables;
  lmbench prints through the bandwidth + context-switch sections;
  libc-bench prints its full result list; cyclictest prints all 4 subtest
  blocks with hackbench stress applied and then killed successfully.
- Every line that still cannot print has a named blocker.
- Values recorded next to the OJ baselines in the review packet, plus an
  optimization shortlist (worst ratio first) for a later tuning task.
- No regressions; build green; committed; push or record blocker.

Run: same official-image shape as TASK-023.

Return must include: per-group measurement tables vs baselines, fixes
made, remaining blockers, diff stat, harness results, commit hash,
publication status.

## M5 Queue — Hardening, Score Ramp, Endgame (TASK-030..034)

### TASK-030: Force-kill completeness + kernel memory resilience

Status: blocked
Executor: Hermes/Codex
Priority: P0 — PROMOTED AHEAD OF TASK-024 by the 2026-06-12 scope ruling.
TASK-023's v3 diagnosis gate refuted the settime hypothesis (all
clock_settime* return ENOSYS and run clean in isolation), which unifies
both open blockers — the cyclictest-musl stall (task 6) and the
ltp-glibc stall (task 18443) — into ONE root cause: a task force-killed
while blocked in a kernel wait future (wait4 / syscall 260 in both
cases) never completes its exit path, so whoever waits on it goes silent
forever. That single defect is what keeps TASK-023 from closing and what
would burn judge time on a bad day.

PHASE A OUTCOME (2026-06-12 ~21:25 CST): two bounded iterations both
failed on the SAME class (cyclictest-musl mass kill -> parent shell task
6 in wait4 killed -> 120s silence); the sentinel stopped iteration 3 as
out of bounds, rescued the WIP (289a927, later reverted from main to
restore the known-good kernel — recover it from history when resuming),
and closed the run blocked. Phase A is now DEFERRED WITH MITIGATIONS
(cyclictest skipped; ltp last; global deadline bounds the damage) as
opportunity card 030-A2 below. THIS task's active scope is Phase B
(memory resilience, items 1,2,4,5,6 and the leak-audit part of 3) at its
original queue position after TASK-024.

OPPORTUNITY CARD 030-A2 (dormant — reopen only when triggered):
- Trigger: OJ or local full-run evidence that random wait4-kill stalls
  truncate >30% of the reachable ltp tail, or TASK-027's sweep math
  demands it.
- FIRST strategy to try on reopen (cheaper by an order of magnitude than
  fixing force-kill semantics): KILL-CHILDREN-FIRST — when the per-task
  watchdog times out a task that is BLOCKED IN wait4, do not SIGKILL the
  waiter; SIGKILL its children instead. The children's exits let wait4
  return naturally and the parent exits through the NORMAL path — the
  broken force-kill exit path is never exercised. Estimated tens of
  lines in the watchdog kill-selection logic.
- Budget on reopen: 2 iterations against the cyclictest pair gate, then
  stop either way.

EXECUTION ORDER RESCOPE (2026-06-12, superseded by PHASE A OUTCOME
above for ordering; kept for history):
- Phase A (FIRST, gates everything): force-kill completeness — item 3b
  below. Flagship regression gates, both already scripted from the
  TASK-023 closures: (1) the cyclictest pair gate must end with
  cyclictest-musl printing END after the hackbench kill storm; (2) an
  ltp-glibc segment gate around the v2 stall window (cases ~150-180 by
  bin order, including clock_settime*) must run through without a 120s
  silence. Repair iterations on Phase A are cheap (gates run in
  minutes); budget up to 3 iterations, same 2-strikes rule per error
  class.
- Phase A acceptance doubles as TASK-023's final acceptance: after the
  gates pass, run ONE LA full + ONE RV full (survivability bar). Both
  green => mark TASK-023 `completed (partial: cyclictest skipped;
  settime follow-up -> TASK-029)` in the same closing commit.
- Phase B (after A is green): the memory-resilience scope below (items
  1,2,3,4,5,6). If the run's 6h hard wall approaches, Phase B may be
  split out and closed as a follow-up run; Phase A alone with green
  fulls is an acceptable partial closure (`030-A accepted`).
- Hard wall: 6h. Never start TASK-024 work inside this run.

Goal:
Make kernel memory exhaustion survivable and rare: an allocation failure
must never panic the machine (kill the offending task instead), exited
tasks must give back everything they took, and a full profile-A run must
be repeatable back-to-back without memory creep.

Observed:
- TASK-023 real-image run v4 (2026-06-11, `/tmp/task023-real-logs/
  la-full-v4.log`): lmbench-glibc at 541s died with
  `panic: 'memory allocation of 144 bytes failed'` — a 144-byte allocation
  failing means the kernel heap was exhausted or hopelessly fragmented
  after ~9 minutes of mixed load.
- The TASK-023 follow-up may have band-aided the direct trigger (v5 ran
  lmbench-glibc past 361s with real output); this task is the systematic
  close-out. Read the final TASK-023 packet first and do not redo what it
  already fixed.
- KILLED-TASK EXIT-PATH CASE (from TASK-023 closure, 2026-06-12 — now THE
  flagship scenario for this task): in the LA cyclictest pair gate, the
  per-task watchdog killed parent shell `task 6` while it was blocked in
  syscall 260 (`wait4`) — log line `kernel watchdog: task 6 syscall 260
  exceeded wall-clock limit; killed with SIGKILL semantics` — and killed
  92 tasks total, yet initproc never observed the group command's exit
  and the console stalled forever (HARNESS STALL after 120s). Conclusion:
  a force-killed task blocked in a kernel wait future does not complete
  its exit path (exit_code never set / future never re-polled / children
  never reparented+reaped). Three perimeter fixes (0e984f3 drain,
  8bba9d1 lighten purge, 5f09a30 avoid scheduler-wide purge) did NOT
  clear it. Logs:
  `/tmp/task023-real-logs/la-cyclictest-pair-{8bba9d1,5f09a30}.log`.
  Because of this, cyclictest now runs LAST in group order and
  `cyclictest-musl` is SKIPped — re-enabling it is gated on THIS task.

Required work (in this order):
1. Inventory the failure mode: where does Rust's allocation error path go
   today (alloc_error_handler -> panic?). Catalog kernel allocation sites
   reachable from user load: task structs, page tables, fd tables, pipe
   and socket buffers, VFS/ext4 caches, console/log buffers, Vec growth in
   syscall handlers.
2. No-panic allocation policy: on allocation failure in a syscall/user
   context, fail the operation (ENOMEM) or kill the offending task
   (SIGKILL-like, truthful nonzero exit) and reclaim; reserve panic for
   genuinely unrecoverable contexts (early boot, interrupt path). Use
   fallible allocation (`try_reserve` or checked wrappers) on the paths a
   user program can drive with unbounded sizes.
3. Leak audit — for EVERY task-exit path (normal exit, exit_group, signal
   death, per-task watchdog kill, group watchdog kill): page tables and
   user frames freed, fd table dropped (sockets/pipes closed, buffers
   freed), futex/robust-list and timer state cleaned, TASK_MAP entry
   removed. The watchdog force-kill path is the most likely leaker — it
   was added recently.
3b. Force-kill completeness (the cyclictest case): killing a task that is
   blocked inside a kernel wait future (wait4, futex, pipe/socket read,
   nanosleep, poll) must (a) wake/unblock that future immediately, (b)
   have every kernel wait loop check the kill flag each iteration and
   return early, (c) drive the full exit path: exit_code set, resources
   reclaimed, children reparented to initproc and reapable, waiters (like
   initproc's group wait) notified. Regression test: replay the
   cyclictest-musl scenario (background hackbench storm + parent shell in
   wait4 + mass watchdog kill) and require the group's END marker to
   print — the TASK-023 pair-gate harness invocation is the ready-made
   test.
4. Cache bounds: any block/page cache (lwext4 buffers, dentry-ish maps,
   socket backlogs) must have an upper bound or per-group reclaim hook;
   between-group reaping should also trigger cache trim.
5. Instrumentation (gated, cheap): print a one-line heap watermark
   (used/free/peak) at each group END so every future full-run log doubles
   as a leak chart. Keep it on — it is diagnostic, not test output.
6. Soak proof: run the full profile-A multi-group sequence TWICE
   back-to-back inside one QEMU boot (or two consecutive boots if the
   harness cannot loop groups) on BOTH architectures; the second pass must
   not OOM and the per-group watermarks must not climb monotonically.

Allowed files / Forbidden: same as TASK-023 (kernel/harness/docs/workflow
files; no judge submission; no fake output; no Mac-side kernel work).

Acceptance:
- A deliberate allocation-bomb probe (local-only test binary that mmaps/
  forks until ENOMEM) is killed cleanly: no kernel panic, other tasks and
  the group sequence continue, memory returns to baseline afterward.
- lmbench-glibc and lmbench-musl complete their full script within budget
  on both architectures with zero `memory allocation ... failed` panics.
- Soak run (step 6) passes on both architectures; watermark table recorded
  in the review packet.
- No regressions: basic 408 set, busybox, lua, libctest streams unchanged.
- Build green; committed; push or record blocker.

Run: same official-image command shape as TASK-023 plus the soak and
allocation-bomb reproductions (record exact commands).

Return must include: allocation-failure policy diff summary, leak-audit
findings table (path -> leak found? -> fix), watermark tables before/after,
soak logs, diff stat, commit hash, publication status.

Result (2026-06-12 local sentinel stop, run `TASK-030-20260612-192204`):
- Phase A did not pass. Iteration 1 and iteration 2 of the focused LA
  cyclictest pair gate both reproduced the same failure class: mass watchdog
  kills ending with parent shell `task 6 syscall 260` (`wait4`) and then
  `HARNESS STALL: no console output for 120s`.
- The remote run then started iteration 3 despite the standing 2-strikes rule
  for the same error class. Local Codex treated that as a governance boundary,
  rescue-committed the WIP, stopped the run/container, and forced the Hermes
  status to blocked.
- Sanitized WIP commit: `289a927` (`TASK-030 WIP rescue after pair-gate repeat
  stall`) preserves the bounded kernel attempt without committing generated
  `.hermes` images.
- TASK-023 remains blocked; TASK-024 and OJ resubmission remain blocked pending
  a new scope ruling.

### TASK-031: LTP batch #2 — credentials, limits, clocks, proc surface

Status: pending
Executor: Hermes/Codex

Goal:
Second LTP cluster pass, driven by TASK-027's measured cluster table.
Expected dominant clusters (verify against the real table before coding):
uid/gid/cred family (getuid/setuid/setresuid/groups), rlimit/prlimit64,
prctl basics, sysinfo, clock family completeness (clock_getres,
clock_nanosleep flags, timer_create/settime basics), sched_* getters,
personality/arch_prctl no-ops, and the /proc files LTP's tst_ library
reads per-case. Cheap graceful-error coverage counts: a syscall that
honestly returns EPERM/EINVAL/ENOSYS in the documented way often turns a
TBROK case chain into a clean pass elsewhere.

Required work:
1. Re-sweep musl-rv ltp with the post-027 kernel; refresh the cluster
   table (case counts per cluster).
2. Implement the top clusters by projected unblocked-cases-per-effort;
   keep a strict no-panic/no-hang bar throughout.
3. Re-sweep all four platform-runs; update counts.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- musl-rv `FAIL LTP CASE <name> : 0` count improves by >= +150 over the
  TASK-027 post-fix count (or the measured ceiling is documented with the
  blocking clusters named); all four platform-run counts re-recorded; no
  freezes/panics; no regressions in earlier groups; build green;
  committed; push or record blocker; updated cluster table for batch #3.

Run / Return: same shape as TASK-027.

### TASK-032: LTP batch #3 — memory/IPC clusters + sweep coverage rebalance

Status: pending
Executor: Hermes/Codex

Goal:
Third LTP cluster pass: memory and IPC semantics — mmap family edge flags
(MAP_FIXED/MAP_POPULATE/partial unmap), mprotect/madvise semantics, shared
memory (SysV shm*, POSIX shm_open via /dev/shm), SysV semaphores/message
queues or honest ENOSYS, mremap basics — plus a coverage rebalance: with
fail-fast now much faster, re-measure cases/second and raise the ltp
budget (shrinking perf-group budgets if they finish early) so the sweep
covers materially more of the ~8.5k bin entries per libc.

Required work:
1. Refresh cluster table post-031; implement the memory/IPC clusters.
2. Coverage math: measured cases/second x budget => projected coverage;
   rebalance profile budgets within the <=6600s/arch cap; record the new
   truncation point (or full coverage) per platform-run.
3. Full four-platform re-sweep with counts.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- musl-rv pass count +150 over post-031 (or documented ceiling); sweep
  coverage (cases attempted) increases by >= 25% per libc or reaches the
  full bin list; no freezes/panics/regressions; build green; committed;
  push or record blocker.

Run / Return: same shape as TASK-027, plus the coverage/budget math table.

### TASK-033: Performance tuning against OJ baselines

Status: pending
Executor: Hermes/Codex

Goal:
Performance points are baseline-relative: every emitted metric that beats
or approaches its baseline pays, every metric far below baseline leaves
points on the table. Using TASK-029's measurement-vs-baseline table, fix
measurement-validity bugs first, then optimize the worst ratios.

Inputs and known leads:
- TASK-029's "optimization shortlist (worst ratio first)".
- Known invalid measurement: negative pagefault latency (clock
  monotonicity/resolution) — must already be fixed in 029; re-verify.
- v5 evidence says several lmbench numbers already beat baseline
  (fork+/bin/sh 171ms vs 920ms) — do NOT waste time where we already win;
  rank strictly by (baseline_ratio x row count).
- Likely losers to check: iozone throughput modes (ext4 write path,
  block-size handling, redundant flushes), bw_pipe/bw_file_rd (copy
  counts per byte), lat_ctx (scheduler ping-pong), libc-bench
  malloc_thread_stress wall time (futex contention), cyclictest jitter
  (timer resolution + wakeup latency under hackbench load).

Required work:
1. Build the ranked deficit table (metric, ours, baseline, ratio, est.
   points at stake) for all perf groups on both arches/libcs.
2. Attack the top deficits with targeted kernel work (copy reduction,
   cache behavior, scheduler/timer latency); re-measure after each change;
   keep a strict no-regression gate on functional groups.
3. Stop at diminishing returns: record the final table and the
   not-attempted tail with reasons.

Allowed files / Forbidden: same as TASK-023.

Acceptance:
- Ranked deficit table before/after in the review packet.
- At least the top 5 deficit metrics improve measurably (>=2x toward
  baseline or to within 20% of baseline, whichever comes first), with no
  functional-group regression on either architecture.
- Build green; committed; push or record blocker.

Run / Return: same shape as TASK-029.

### TASK-034: Final regression gate, docs compliance, submission endgame

Status: pending
Executor: Hermes/Codex (Claude/user for submission decisions)

Goal:
Convert everything into a safe final-week posture: a frozen, fully
regression-tested kernel, complete contest-compliance documentation, and a
submission cadence that locks points before the 2026-06-30 23:59 deadline.

Required work:
1. Full-suite regression gate (run before EVERY remaining OJ submission):
   official-image clean-checkout `make all`; OJ-shaped full profile-A on
   BOTH architectures on the real pre-20250615 images; harness green
   including stall/panic detectors; total wall clock per arch within
   budget; per-group counts not lower than the previous accepted run
   (tracked in a counts file in the repo so regressions are mechanical to
   spot).
2. Docs compliance audit against the contest rules in
   `contest_capture/比赛要求_题目设置_测试点整理.md`: design document
   (architecture, what we changed vs the ByteOS baseline and why,
   problems/solutions), explicit non-original-source attributions
   (ByteOS commit, lwext4, testsuite), AI-usage disclosure summarizing
   AGENT_LOG.md (models, scenarios, commit trailers), license statement
   (GPL/Apache/BSD/Mulan for code, CC-BY-SA 4.0 for docs), and the >=8
   commented-commit history check (already far exceeded — verify and
   record the count).
3. Submission endgame schedule (user executes the clicks):
   - After each accepted task from now on: push + user OJ rerun + record
     the score row in `.hermes/oj-scores.csv` and a Post-OJ review.
   - From 2026-06-27: at most ONE risky change per day, each behind the
     full regression gate; submit daily to lock the best score.
   - 2026-06-29: feature freeze — only red-fix commits (regressions,
     crashes); final OJ submission with comfortable margin before
     2026-06-30 23:59; verify the GitLab repo visibility/state matches
     contest requirements for the stage deadline.
4. Risk drill: rehearse a rollback — keep the last-known-best commit
   tagged (e.g. `best-score-NNNN`) so a bad late submission can be
   reverted to a known-scoring state within minutes.

Allowed files: all workflow/docs files, `harness/`, `scripts/`; kernel
only for red fixes found by the gate.
Forbidden: judge submission by automation; weakening any detector; new
features after 2026-06-29.

Acceptance:
- Regression gate documented and executed at least once end-to-end with
  all-green results recorded.
- Docs compliance audit checklist fully ticked in a review packet, gaps
  fixed (or listed with owners and dates).
- `best-score` tag exists and the rollback drill is documented.
- Endgame calendar acknowledged in HANDOFF.

Return must include: gate results, counts file diff, docs checklist,
tag name, calendar, commit hash, publication status.

## Rolling LTP batches (TASK-035+)

After TASK-034's framework is in place, keep cloning the TASK-031/032
template as TASK-035, 036, ... whenever the schedule allows — each batch
driven by the freshest cluster table, each lifting the musl-rv pass count
by a stated amount with all four platform-run counts re-recorded, until
LTP marginal ROI drops below remaining perf tuning or the freeze date.
Re-estimate the 50k path against real OJ numbers after every submission
and record it in the M2 score map and `.hermes/oj-scores.csv`.
