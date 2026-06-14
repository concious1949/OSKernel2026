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

## 2026-06-14 19:58 TASK-028 network loopback below acceptance  [status: PARKED]
- What blocked: iperf/netperf thresholds were not met after loopback repairs;
  best rows were RV musl iperf 2/6 and LA musl iperf 3/6, while netperf stayed
  0/5 or failed to reach client rows.
- Evidence: rescue commit `61b3671` on `wip/TASK-028`; review packet
  `review_packets/2026-06-14-TASK-028-network-loopback.md`; run
  `TASK-028-20260614-175909`; logs under `/tmp/task028-net/logs/`.
- Tried: `/dev/null` EOF/ioctl/poll hardening, pselect fd bounds and
  killed-task check, network-server watchdog budget exemption, and listener
  lifetime fix that recovered BASIC_TCP/PARALLEL_TCP.
- Pipeline action taken: parked; advanced to TASK-029.
- For Claude: decide whether to resume network from `wip/TASK-028` focused on
  UDP readiness/read/shutdown semantics and LA daemon wait, or defer until
  TASK-024 glibc loader work removes the glibc-side 139/GLIBC_PRIVATE blockers.

## 2026-06-14 21:28 TASK-029 performance groups below acceptance  [status: PARKED]
- What blocked: performance groups produced useful positive measurements but
  did not complete START->END on all arches/libcs; glibc remains gated by
  TASK-024 and musl still has libcbench/lmbench blockers.
- Evidence: commit `c560d18` on local/remote `wip/TASK-029`; review packet
  `review_packets/2026-06-14-TASK-029-performance-groups.md`; run
  `TASK-029-20260614-200131`; logs under `/tmp/task029-perf/logs/`.
- Tried: monotonic user-clock clamp, CPU affinity/sysfs surface, futex
  flag/bitset handling, `/dev/null` ioctl/poll readiness, and focused perf
  matrix runs.
- Pipeline action taken: parked; attempted `git push origin wip/TASK-029` but
  the push hung with no output and was interrupted; advanced to TASK-031.
- For Claude: resume from `wip/TASK-029` after publishing the branch; decide
  whether to target lmbench fork/exec/shell, LA libcbench thread pressure, or
  wait for TASK-024/TASK-030 dependencies to clear.

## 2026-06-14 22:03 TASK-024 glibc-RV loader focused gate still 139  [status: PARKED]
- What blocked: focused RV `basic-glibc` starts then exits code 139 before any
  basic case output; `basic-musl` still runs 32 cases and prints END.
- Evidence: run `TASK-024-20260614-215919`; log
  `/tmp/task024-logs/rv-basic-4.log`; inventory captured from staged sdcard
  masters; no code commit was made by the remote run.
- Tried: confirmed loader/lib inventory and ran official-image focused basic
  gate after the current path-order WIP; `GLIBC_PRIVATE` string no longer
  appears, but dynamic startup still segfaults.
- Pipeline action taken: parked; advanced to TASK-surface per Claude's
  authoritative dispatch order in `HANDOFF.md`.
- For Claude: continue glibc-RV from the focused 139-at-startup evidence;
  likely next step is tracing early dynamic startup before `Testing` output,
  not another broad loader-path retry.

## 2026-06-14 22:51 TASK-surface fixed easy repros but blocked by basic-4  [status: PARKED]
- What blocked: surface WIP fixed focused iperf daemon and cyclictest/`$!`
  repros, but cannot promote because RV basic-4 still fails at
  `basic-glibc` exit 139 before case output.
- Evidence: commit `6c6417c` pushed to `origin/wip/TASK-surface`; review
  packet `review_packets/2026-06-14-TASK-surface-kernel-surface-gaps.md`;
  run `TASK-surface-20260614-223058`; logs under `/tmp/task-surface-logs/`.
- Tried: `/sys/devices/system/cpu/online`, `sched_getaffinity`, signal target
  pid resolution, thread clone process id preservation, and cyclictest group
  re-enable for focused repro.
- Pipeline action taken: parked; WIP branch published; resume LTP grind next
  per `HANDOFF.md`.
- For Claude: once TASK-024 clears RV glibc basic-4, rebase/verify
  `wip/TASK-surface` and decide whether it can promote to main.
