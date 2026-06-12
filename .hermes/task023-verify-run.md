# TASK-023 VERIFY RUN (binding, 2026-06-12 ~21:30 CST)

PURE VERIFICATION. ZERO repair authority. You are confirming the
known-good kernel (main at tag `known-good-20260612`, after the 289a927
WIP revert) on BOTH architectures so TASK-023 can close as
`completed (risk-accepted)`. Any kernel edit, any "quick fix", any new
repair round is a VIOLATION of this directive.

Steps:
1. `git pull` to main (verify HEAD contains the revert commit
   `a11a69f`); official-image `--network none` rebuild; confirm ELF
   `kernel-rv` and `kernel-la`.
2. LA full: fresh /tmp copy of the staged LA master, profile-A,
   TIMEOUT_SECONDS=6600 STALL_TIMEOUT_SECONDS=120. Survivability bar
   only (markers/skip honored, no stall >120s, no panic, poweroff, basic
   32/32, busybox/lua streams intact).
3. RV full: SAME shape with the RV master via ./harness/run-rv.sh. This
   is the FIRST RV full ever — treat every observation as evidence.
4. Outcomes:
   - BOTH green: append the verify results + per-group seconds (both
     arches) to review_packets/2026-06-12-TASK-023-closure.md; flip
     TASK-023 to `completed (risk-accepted: force-kill defect carried
     with skip/ltp-last/global-deadline mitigations -> dormant 030-A2;
     post-LTP sibling damage -> TASK-025; settime semantics ->
     TASK-029)`; update HANDOFF (next dispatch TASK-024; OJ resubmission
     UNBLOCKED — recommend the user submits promptly); commit with
     trailers (local Mac pushes).
   - ANY failure (stall, panic, RV-specific breakage): capture log path
     + last 30 lines + which group, COMMIT THE EVIDENCE ONLY, leave
     TASK-023 blocked, stop. The follow-up is a user scope decision —
     note in your summary whether the failure class is (a) the known
     wait4-kill stall (data point for 030-A2's trigger), or (b) anything
     new.
5. Hard wall: 2.5 hours. No OJ submission. No TASK-024 work. Never touch
   the staged masters.
