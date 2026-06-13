# TASK-023 resume after Codex 503

Resume the narrow TASK-023 follow-up after `TASK-023-20260612-125630`.

The previous run exited 1 because the remote Codex API returned repeated
503 errors:

- `No available OpenAI accounts in this group support web search`
- Run exit: `1`

This was not a technical validation failure. Preserve and continue the
targeted work already present in the WSL dirty tree:

- `kernel/crates/executor/src/executor.rs`
- `kernel/kernel/src/tasks/initproc.rs`

Current targeted direction from the interrupted run:

- Fix leftover queued/exited user tasks after cyclictest/hackbench.
- Ensure `cyclictest-musl` does not create a 120s console stall after
  `cyclictest-glibc`.
- Recent candidate changes included:
  - scheduler/task-queue purge for exited user tasks,
  - stronger `kill_all_tasks` drain/reap accounting,
  - timeout classification checks deadline before exit code,
  - `cyclictest-musl` group budget 90s,
  - `cyclictest-musl` per-task budget 15s.

Required continuation:

1. Inspect the dirty WSL changes and commit them once they are coherent.
2. Re-run the focused pair gate:
   `cyclictest-glibc,cyclictest-musl` on LA with
   `STALL_TIMEOUT_SECONDS=120`.
3. If the pair gate reaches END for both groups with no harness stall,
   run exactly one LA full survivability validation.
4. If LA survivability passes, run exactly one RV full validation.
5. Write the TASK-023 closure packet, update workflow files, commit, and
   push if accepted.

Do not restart the broad LA repair loop. Do not create `final-v10+`.
Do not start TASK-024 inside this run. Do not submit OJ.
