# TASK-030-A2 SHIP-VERIFY (binding, 2026-06-13 ~11:30 CST)

RULING by Claude (Opus): the cancel war is WON enough to ship. RV cancel
family is fully fixed (A2-v2, committed 91eb559). The two LA holdouts are
now low-value and contained: `pthread_cancel_sem_wait` crashes status 139
but the group prints END and continues (a CONTAINED user crash, not a
kernel panic); only `pthread_exit_cancel` still stalls, and the ltp tail
it could cost on LA scored 0 on the last OJ anyway. We bank the win, ship,
then advance. This run is VERIFY + version-management ONLY — no cancel
repair.

## Step 1 — verify current main HEAD on BOTH arches
Build current main (HEAD, includes RV fix + LA experiments f2a6704 +
reorder); official image, --network none; confirm ELF kernel-rv/kernel-la.
Then fresh /tmp copies of BOTH staged masters:
- RV full (./harness/run-rv.sh, TIMEOUT 6600, STALL 120): the WIN CHECK —
  RV MUST now get PAST libctest-musl pthread_cancel_points and reach the
  perf groups + ltp (this is the ~100pt RV recovery). Record which groups
  print END on RV.
- LA full: MUST reach poweroff/QEMU-exit. libctest-musl may crash/stall on
  pthread_exit_cancel; that is acceptable IF the run still powers off and
  every group BEFORE libctest (basic/busybox/lua/perf) printed END.

## Step 2 — ONE allowed corrective (version management, not repair)
IF the RV win regressed (RV no longer passes libctest — i.e. f2a6704's
shared-path LA experiments broke RV): `git revert` f2a6704 only (keep
91eb559 RV fix + the reorder), rebuild, re-run RV full + LA full once.
This is the ONLY code action permitted. No new cancel work.

## Step 3 — close-out and ship
On a satisfactory verify (RV reaches perf+ltp; LA powers off):
- Write `.hermes/OJ-READY.md`: HEAD commit, the per-arch group-END
  summary, expected delta vs 712 (RV perf+ltp recovery), one-line "submit
  now" rationale.
- Mark TASK-030 card: "A2 COMPLETE (RV cancel delivery fixed; LA
  pthread_exit_cancel stall + sem_wait 139 parked as dormant 030-A3,
  contained by reorder + ltp-last + global deadline)". Phase B (memory)
  stays pending at its queue slot.
- Close TASK-023 as `completed`: its verify-run red WAS this exact RV
  pthread_cancel stall, now fixed. Update the closure packet + HANDOFF
  (OJ resubmission UNBLOCKED).
- Re-enable relay (touch .hermes/autopilot.enabled) so autopilot advances
  to TASK-024.
- Commit (pathspec); local Mac pushes through 502s.

## Budget
Hard wall 2.5h (it is a verify, not a repair). If LA does NOT power off
(catastrophic wedge, global deadline failed), that is a NEW finding ->
evidence + escalate E8. Never: OJ submission (human only), TASK-024 work,
cancel repair, touching staged masters.
