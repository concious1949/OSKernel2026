# OJ-READY — STATUS: GO (restored to the 712 floor — submit now)

UPDATED 2026-06-14 (Opus). The 1b137b4-lineage submission scored 289 — a
REGRESSION: the unverified RV-cancel + af1080b loader WIP broke RISC-V
basic (RV basic 102->19/0; LA stayed 102). main kernel/ has been RESTORED
to the confirmed-712 commit 0fad45e (byte-identical kernel -> rebuilds to
the 712 binary).

ACTION: submit GitLab main now -> restores total 712.2.

LESSON ENFORCED GOING FORWARD: never put unverified kernel changes on
main. The judge-as-verifier gamble cost 712->289. From now: every kernel
increment is verified (full basic on BOTH arches, on the now-stable WSL
VM) BEFORE it reaches main; WIP stays on wip/<TASK> branches. main only
moves up from a verified state, never sideways into unverified WIP.

Recoverable work (in git history / branches, to re-verify one-by-one):
- 025 LTP scoring infra (procfs/meminfo + named-case fix) — likely safe,
  re-verify first.
- RV cancel delivery (91eb559) — SUSPECT for the RV basic break; verify
  in isolation.
- af1080b glibc loader WIP — SUSPECT; verify in isolation.
