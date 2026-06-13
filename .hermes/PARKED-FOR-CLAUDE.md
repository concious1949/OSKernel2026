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
