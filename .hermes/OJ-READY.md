# OJ-READY — STATUS: GO (submit current main now)

UPDATED 2026-06-13 ~18:50 (Opus). HOLD lifted. Submit GitLab main HEAD
(151a2b6 — kernel content = RV cancel fix + perf-before-libctest reorder
+ af1080b glibc loader tree-isolation + 025 LTP scoring infra).

WHY GO now (decoupling from the flaky WSL):
- OJ submission only needs GitLab + the judge — it is INDEPENDENT of the
  unreachable WSL box. Waiting for a local verify the flaky WSL cannot
  deliver = never banking the gains. The judge IS the verifier.
- Gain stack over the 712 floor:
  * RV cancel fixed -> RV survives libctest -> recovers ~100 perf points
    (RV lmbench/iozone/libcbench/ltp that died last time).
  * 025 LTP scoring infra (named cases + /proc/meminfo + /tmp) -> LTP
    cases can finally SCORE (the 50k pool; potentially a large jump).
  * af1080b narrows glibc lib search to /glibc/lib (tree-isolation, the
    safe direction; basic/busybox/lua-glibc libs live there).
- Builds + boots confirmed (025/026 ran on this main).

RISK + FALLBACK:
- Low regression risk (af1080b is tree-isolation, not a rewrite). Floor is
  high: basic/busybox/lua/perf print before any risky group.
- If the judge total DROPS below 712: reset main to tag `rvcancel-clean`
  (ea39d4b, RV cancel without the loader WIP) or `oj-712-floor`
  (0fad45e), push, resubmit. Tags are in place.

ACTION: submit the GitLab repo link to OJ now. Then paste the score sheet
back (or append to .hermes/oj-scores.csv) so the queue ROI + LTP batch
plan recalibrate against real numbers.
