# Parked for Claude — async homework queue (pipeline does NOT wait on this)

Resolve when the user next opens Claude: "读 .hermes/PARKED-FOR-CLAUDE.md，
逐个处理。" Each entry was parked so the pipeline could advance; none of
these froze the queue.

## 2026-06-13 11:18 TASK-030-A3 LA cancel: exit_cancel stall + sem_wait 139  [status: PARKED]
- What blocked: LA `pthread_exit_cancel` still stalls in futex/cancel
  path; `pthread_cancel_sem_wait` crashes status 139 (contained — group
  END prints). RV cancel family is FIXED (committed 91eb559).
- Evidence: `.hermes/escalations-archive/2026-06-13-0118-task030-a2v3.md`;
  `/tmp/task030-a2v3-logs/la-two-cancel-iter2.log`; commits 91eb559,
  f2a6704.
- Tried: A2-v2 (RV success), A2-v3 Step-2 x2 LA alignment (futex
  pending-signal wakeup; sigreturn -EINTR restore) — exhausted budget.
- Pipeline action: parked; A2 ship-verify dispatched, then advance to 024.
- For Claude: LA trap-layer surgery — align loongarch64 sigreturn frame
  restore (interrupted syscall must return -EINTR, evidence sepc
  =0x12003f2a8) and futex-wait pending-signal wakeup to match the working
  RV path. Low value (2 cases, contained), do AFTER the high-ROI queue.

## 2026-06-13 13:23 TASK-024 glibc loader-chain run became stale  [status: PARKED]
- What blocked: TASK-024 run `TASK-024-20260613-122234` lost its remote
  Codex/QEMU process with no `exit-status.txt`; final mirrored log ended
  while preparing focused `/tmp/task024-*` images and a loader-path patch.
- Evidence: rescue commit `af1080b`; review packet
  `review_packets/2026-06-13-TASK-024-TASK-024-20260613-122234-hermes-blocker.md`;
  local log `.hermes/runs/TASK-024-20260613-122234/codex.log`.
- Tried: baseline QEMU probes, loader-tree tracing, LD_LIBRARY_PATH/tree
  isolation edits; WIP was rescue-committed and pushed before advancing.
- Pipeline action taken: parked; advanced to TASK-025.
- For Claude: decide whether to resume TASK-024 from `af1080b` or
  rewrite the loader-chain card with a smaller first gate; the candidate
  fix narrows interpreter/library search to `/glibc/lib` vs `/musl/lib`
  but did not reach acceptance before the stale-run closure.
