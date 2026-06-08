# Handoff

Last updated: 2026-06-08 18:10 Asia/Shanghai

## Current Goal

Build the multi-agent workflow scaffold first. Do not select a kernel baseline
until Claude/user decides.

## Current State

- Contest materials are saved under `contest_capture/`.
- Workflow scaffold has been created.
- No git repository exists yet at the start of TASK-001.
- No baseline kernel exists.
- No real `kernel-rv` or `kernel-la` exists.
- Harness must fail until a real kernel exists.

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

## Open Tasks

- Ask user before `git init` for TASK-002.
- Verify remote Docker execution path for TASK-003.
- Wait for Claude/user baseline strategy for TASK-004.

## Last Known Checks

`./harness/run-rv.sh` exits with status 2 because `kernel-rv` does not exist.
This is expected before baseline selection and prevents false green progress.

## Do Not Repeat

- Do not re-scrape contest materials unless a source changes.
- Do not create placeholder kernels to make checks green.
- Do not let Codex pick the baseline by itself.
