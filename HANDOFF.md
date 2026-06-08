# Handoff

Last updated: 2026-06-08 19:55 Asia/Shanghai

## Current Goal

Sync Claude's macro strategy into the workflow, then prepare for M0 baseline
diligence. Exact baseline repository/commit is not locked until M0 real testing.

## Current State

- Contest materials are saved under `contest_capture/`.
- Workflow scaffold has been created.
- No git repository exists yet at the start of TASK-001.
- No baseline kernel exists.
- No real `kernel-rv` or `kernel-la` exists.
- Harness must fail until a real kernel exists.
- Git repository has been initialized locally.
- GitLab remote is set to
  `https://gitlab.eduxiji.net/T2026104229910571/oskernel2025-x.git`.
- First commit: `049822a` (`TASK-001 scaffold agent workflow`).
- Second commit: `3b99e29` (`TASK-003 record remote execution probe`).
- GitLab push now works using the explicit HTTPS username
  `T2026104229910571`.
- Remote GitLab had an existing `Initial commit` (`54e38bd`) with `README.md`.
  It was merged into local history with merge commit `fe2048e`, then pushed to
  `origin/main`.
- Remote WSL server is reachable at `ssh -p 2222 lenovo@100.92.143.96`, but
  Docker/QEMU are not currently available in remote PATH.
- Dedicated Mutagen sync session `oskernel-sync` now syncs this project to
  `/home/lenovo/oskernel2025-x`, including `.git`.
- Push workflow is documented in `GIT_WORKFLOW.md`.
- If Claude weekly quota is exhausted, local GPT-5.5 may temporarily perform
  Claude/Opus-style planning and review, with baseline/license/compliance
  decisions marked provisional unless user-confirmed.
- Claude strategy is now: fork a dual-architecture baseline, prefer
  Starry/starry-next family, use Rust, run RISC-V first and align LoongArch per
  test group, and score by ROI order.
- M0 static clone phase is done on remote under
  `/home/lenovo/oskernel2025-x/.m0-baselines/`.
- Official-image build/run is blocked because Docker daemon is not available
  from remote WSL yet.

## Completed

- Captured contest requirement summary and test point information.
- Confirmed OJ task is `2026年OS内核实现赛-全国赛初赛`.
- Confirmed test suite source is `oscomp/testsuits-for-oskernel`, branch
  `pre-2025`, commit `3bcbbc06d2ebaee3d0d46e4d82a5617656685673`.
- Created workflow files: `PROJECT_GOAL.md`, `ACCEPTANCE_CRITERIA.md`,
  `TASK_QUEUE.md`, `AGENT_LOG.md`, `DECISION_LOG.md`, `HANDOFF.md`,
  `MODEL_ROUTING.md`, `CODEX_RULES.md`, `HERMES_RULES.md`, and
  `REMOTE_EXECUTION.md`.
- Created `review_packets/` and harness scaffold.
- Verified remote WSL basics: hostname `LAPTOP-AM2436B4`, x86_64, WSL2, `git`
  and `make` present.
- Created and verified Mutagen session `oskernel-sync`.
- Merged remote initial README commit and pushed local workflow history to
  GitLab `main`.
- Documented GitLab push/account workflow.
- Recorded Claude's strategy in `STRATEGY.md` and aligned workflow docs.
- Cloned M0 baseline candidates on remote and recorded commit hashes.
- Added `.m0-baselines/` to `.gitignore`.

## Open Tasks

- Resolve remote execution blocker: install/enable Docker in WSL or choose a
  different way to run `zhouzhouyi/os-contest:20260510`.
- Run M0 baseline diligence once official-image execution is available.
- Lock exact upstream repo/commit after M0, then fill implementation tasks and
  automate the workflow.

## Last Known Checks

`./harness/run-rv.sh` exits with status 2 because `kernel-rv` does not exist.
This is expected before baseline selection and prevents false green progress.

## Do Not Repeat

- Do not re-scrape contest materials unless a source changes.
- Do not create placeholder kernels to make checks green.
- Do not let Codex pick the baseline by itself.
