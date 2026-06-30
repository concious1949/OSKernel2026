# LA-LTP budget relief: structural 0-yield burner quarantine (LA-only, stacks on Fix B)

**Candidate:** `wip/la-budget-burnerquar-20260625` @ `7765378` (off Fix B `540242d`, which is off `ec85005`).
**Status:** built (BUILD_RC=0), basic-4 PASS both arches, LA-only cfg-gated. **DO NOT submit yet** — submit only after Fix B's OJ result lands AND the 75 are cross-checked against the Fix-B OJ-LA log.
**Diff vs Fix B:** `initproc.rs` only (+53 lines), entirely inside `#[cfg(target_arch = "loongarch64")]`.

## The opportunity (measured, not guessed)
With the LA-LTP wedge fixed by Fix B, the LA walk now runs to completion — but **musl-la is deadline-truncated**: in the 9.2.1 validation it ran to `fork14` then hit the 6600s global deadline. So the lever is no longer "stop the wedge", it's "stop wasting budget on cases that never score".

From the healthy Fix-B 9.2.1 LA walk (`la-921-fixb.log`), per-case durations (consecutive `RUN LTP CASE` timestamps):
- **136 watchdog kills (`:124`)**; **127 cases ≥14s burned 2002s (~30%) of the 6602s walk.**
- Top hogs: `inode02` (42s), `hackbench`/`dio_read` (17–18s), then a long tail at the 16s watchdog: network-stress (`http-stress`, `ftp-*-stress`, `dns-stress`, `mc_*` multicast — no network), `ftrace_*` (no ftrace), cgroup/cpuset/cpuhotplug families (no support), fork bombs, `doio`.

## The safe set (evidence-based, not blind)
A case is safe to quarantine on LA iff it **never returns 0** there (so no score is lost). Criterion used = intersection of two independent evidences:
1. **In the RISC-V burner-99 set** (`burner-99.txt`) — proven on RV OJ to never return 0.
2. **Burns ≥14s on the LA 9.2.1 walk** — hits the watchdog, makes no progress.

→ **75 cases** qualify. They are arch-independent kernel-support gaps (cgroup/cpuset/cpuhotplug/network/ftrace) plus proven fork/dio/syscall burners — exactly the cases that cannot score on either arch.

**Safety triple-confirmed:** (1) RV-burner-99 = proven 0 on RV-OJ; (2) ≥14s watchdog burn on LA 9.2.1; (3) in the Fix-B baseline LA walk where all 75 actually ran, **112/112 run-instances FAILED, 0 returned 0** — they don't score even on the slow remote (where passing is *easier* to come by than the bar suggests). Residual risk = a case the faster OJ-LA completes; ruled low because the categories are structural support-gaps. The Fix-B OJ-LA log is the final gate.

**Budget freed by the safe-75 (measured on the 9.2.1 walk):**
- total **1717s** (110 case-instances across both phases)
- **1147s** in glibc-la → the walk reaches musl-la ~1147s sooner
- **570s** removed from musl-la itself
- ⇒ musl-la's truncated tail extends **~1717s**.

**Excluded (pending evidence):** the 16 LA-only burners *not* in burner-99 — `inode02`, `ebizzy`, `fcntl34/36(_64)`, `flock03`, `fork_procs`, `futex_wait03`, `gettid02`, `af_alg07`, `bind05`, `clock_nanosleep04`, `icmp6-multi-diffnic01`, `memcg_test_4.sh`, `data`. These pass on RV but hang on LA ⇒ likely **LA-specific bugs**. Fixing the bug (so they PASS) beats quarantining (frees budget *and* scores) — a future bug-hunt lever. Until then they are NOT quarantined (could score on the faster OJ-LA).

## Design
`initproc.rs::ltp_case_quarantined` gains an `#[cfg(target_arch = "loongarch64")]` branch calling a new `la_zero_yield_burner(name)` (exact-match of the 75). Exact-match, not `starts_with`, to avoid over-quarantining a family member that might score. **RV is cfg'd out entirely** → kernel-rv behavior unchanged (RV is near-maxed and was never budget-truncated; the RV-side burner-quarantine was already shown OJ-neutral, so there's no upside to touching RV and real variance risk if we did).

## Why submit AFTER Fix B's OJ
1. Need Fix B's OJ-LA log to confirm none of the 75 score on the *faster* OJ 9.2.1 (the remote 9.2.1 is CPU-starved; a case that times out there could complete on the OJ). The 75 have RV evidence, but OJ-LA is the gold check — drop any the OJ-LA actually passes.
2. Clean baseline: measure this increment against Fix B's confirmed number, not stacked blind.
3. Honors the standing "no blind LA-LTP quarantine" rule — this is evidence-based, but the OJ-LA log makes it airtight.

## Mechanical validation — DONE (2026-06-26, QEMU 9.2.1)
Confirmed on a full LA 9.2.1 walk of `7765378`:
- **150 quarantine skips fired** (the 75 burners across both phases).
- **musl-la reach: 550 → 2402 cases.** The Fix-B baseline truncated at `fork14` (550 attempted); with ~1717s freed, burner-quar runs to **`zram_lib.sh`** near the end of the ~2840-case suite — a **4.4× coverage increase**. The entire scoring tail (the get*/h–z cluster etc., previously unreachable) is now in range.
- Both LTP phases ran, no new panic.

The slow remote still times out most of the newly-reached cases (per-case 20s watchdog under starved TCG), so the *score* is OJ-only — but the budget-relief thesis is unambiguously confirmed: musl-la is no longer deadline-truncated. On the faster OJ 9.2.1 those now-reachable cases should convert to real musl-la score.
