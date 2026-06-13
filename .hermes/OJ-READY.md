# OJ-READY — STATUS: HOLD (do not submit current main)

UPDATED 2026-06-13 14:09 CST (Codex duty). The earlier "submit ea39d4b"
guidance is SUPERSEDED. main has advanced to 9c39a60: TASK-025's LTP
scoring-surface repair is completed and pushed, but current main still
contains af1080b — an UNVERIFIED glibc loader-chain WIP (+97 lines in
kernel exec.rs, the universal dynamic-load path) rescued from the
SSH-killed TASK-024 run. The judge builds main HEAD, so submitting now
still risks regressing the glibc groups BELOW the 712 floor. CHARTER iron
rule: never regress a scored capability. So: HOLD.

Reference points (tags):
- `oj-712-floor` = 0fad45e — the last judge-confirmed 712.2 kernel.
- `rvcancel-clean` = ea39d4b — RV cancel fix + reorder, NO loader WIP
  (the clean ~850-expected state, but main has moved past it).

To submit safely again, ONE of:
1. A task closes with a green VERIFY on current main -> the duty session
   writes a fresh OJ-READY pointing to that verified commit. Submit that.
2. OR (faster, if wanted): dispatch a pure ship-verify of current main
   (LA+RV full, survivability + spot-check glibc groups still print
   passes). If clean -> submit; if it regressed glibc -> main is reset to
   `rvcancel-clean` and we submit that (~850).

Until then: NO submission. The pipeline keeps advancing other tasks.
