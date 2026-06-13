# TASK-023 resume after stale run 141337

Resume the narrow TASK-023 follow-up after
`TASK-023-20260612-141337`.

The previous run is stale:

- Hermes pid is no longer alive.
- No `exit-status.txt` was written.
- No Codex/Docker/QEMU process is currently running.

Do not discard the WSL dirty changes. They are the current targeted
candidate fix and must be inspected, completed, committed, and validated:

- `kernel/crates/executor/src/executor.rs`
- `kernel/kernel/src/tasks/initproc.rs`

Remote state observed before dispatch:

- Last committed TASK-023 preservation/fix commit:
  `0e984f3 TASK-023 drain exited cyclictest tasks`
- Dirty candidate after that:
  - make queue purge lighter by not running full `exit()` cleanup while
    holding `TASK_QUEUE`,
  - move/retry purge timing in `kill_all_tasks` so timed-out groups drain
    exited queued tasks after yields.

Required continuation:

1. Inspect the dirty diff, keep it only if coherent, and commit it before
   long validation.
2. Re-run the focused LA pair gate on a fresh `/tmp` image copy:
   `cyclictest-glibc,cyclictest-musl`, `STALL_TIMEOUT_SECONDS=120`.
3. If the pair gate reaches END for both groups with no harness stall,
   run exactly one LA full survivability validation.
4. If LA survivability passes, run exactly one RV full validation.
5. Write the closure packet, update workflow files, commit, and push if
   accepted.

Hard constraints:

- Do not restart the broad LA repair loop.
- Do not create `final-v10+`.
- Do not start TASK-024 inside this run.
- Do not submit OJ.
