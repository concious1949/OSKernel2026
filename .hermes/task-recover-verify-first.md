# RECOVERY TASK (binding, 2026-06-14) — recover lost gains, VERIFY-BEFORE-MAIN

Context: main is back at the confirmed-712 floor (kernel == 0fad45e). The
289 disaster came from putting unverified kernel WIP on main that broke
RV basic. VM is now stable (experimental .wslconfig features removed,
proven 3h+). Recover the lost gains WITHOUT regressing, one verified step
at a time. THE IRON RULE: a kernel change reaches main ONLY after basic
passes FULL on BOTH arches (rv AND la, glibc AND musl) in the official
image. If basic regresses, the change does NOT go to main — report which
change broke it.

Available prior work (in git history / branches):
- 025 LTP scoring infra: commit 9c39a60 (procfs/meminfo + initproc
  named-case fix). SAFE candidate (does not touch RV signal/exit paths).
- 026 rt_sigaction per-arch: branch wip/TASK-026-rtsig (bb5fd1b).
- RV cancel delivery: commit 91eb559. SUSPECT for RV basic break.
- af1080b glibc loader WIP: SUSPECT for RV basic break.

## Step 1 — re-apply 025 LTP infra, verify, main
Cherry-pick / re-apply ONLY the 025 LTP scoring-surface changes
(procfs meminfo + initproc named-case `$(basename)` fix) onto current
main. Build official image --network none. Run basic on BOTH arches:
  TIMEOUT_SECONDS=300 ./harness/run-rv.sh ; ./harness/run-la.sh
ACCEPTANCE for main: basic FULL on rv+la, glibc+musl (no regression from
712). If green -> commit to main, push. If basic regresses -> do NOT
commit; report exactly which case broke and on which arch.

## Step 2 — bisect the RV-basic breaker (diagnose, do not bundle)
On the clean 712 base, test each suspect IN ISOLATION to find what broke
RV basic at 289:
  (a) apply RV cancel (91eb559) alone -> basic both arches -> record.
  (b) apply af1080b loader alone -> basic both arches -> record.
Whichever keeps basic FULL is safe to keep; whichever breaks RV basic is
quarantined (stays on a wip branch with a written root-cause note). Only
the safe ones get re-applied to main (after a combined basic re-verify).

## Step 3 — report
- Which increments are now on main (verified basic-full).
- Which are quarantined and why (the RV-basic root cause).
- New main commit hash; basic results per arch; OJ-readiness.

Budget: 4h. Iron rules: never main without basic-full both arches;
WIP/quarantine on wip/ branches; ltp always last; no OJ submission
(user submits); staged masters read-only.
