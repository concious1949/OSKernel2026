# TASK-023 narrow follow-up: LA cyclictest-musl stall only

This is a strict continuation of `TASK-023-20260611-185622`.

The previous run was stopped by the local boundary coordinator because it
continued past the binding closure rule and reached `la-full-final-v9`.
That run exposed one remaining survivability failure:

- Log: `/tmp/task023-real-logs/la-full-final-v9.log`
- Last group: `cyclictest-musl`
- Failure:
  - `HARNESS STALL: no console output for 120s`
  - `qemu-system-loongarch64: terminating on signal 15`

Do not reopen the broad LA repair loop. Do not chase unrelated content
failures. Do not start TASK-024 work inside this run.

Required scope:

1. First commit or otherwise preserve all useful TASK-023 fixes already in
   the WSL worktree, so they are not left only as dirty Mutagen state.
2. Reproduce only the LA `cyclictest-musl` stall using the staged real LA
   image copy under `/home/lenovo/Downloads/oscomp-sdcard/`.
3. Make the smallest targeted kernel/harness fix needed so the LA full
   profile no longer stalls at `cyclictest-musl`.
4. Run exactly one LA full survivability validation after the targeted fix.
   Acceptance for LA is survivability only: every non-SKIP group gets
   START/END or truthful timeout handling, no output stall >120s, no panic
   or page fault, clean poweroff/QEMU exit.
5. If LA meets the survivability bar, run exactly one RV full validation.
   If RV exposes an RV-only survivability issue, at most one targeted RV
   fix plus one RV rerun is allowed, then close either way.
6. Write `review_packets/2026-06-12-TASK-023-closure.md` with:
   per-round history, LA/RV survivability verdicts and log paths, budget
   table, LTP RUN counts/pass counts, and remaining blockers routed to
   TASK-024/025/026/027/030.
7. Update TASK_QUEUE.md, HANDOFF.md, and AGENT_LOG.md. Mark TASK-023
   accepted only if both LA and RV meet the survivability bar; otherwise
   mark it blocked/partial with the precise remaining survivability blocker.

Hard constraints:

- No further LA `final-v10+` repair loop.
- No OJ submission.
- Keep multi-GB images out of git; copy masters to `/tmp` per run.
- Commit WSL changes before returning.
