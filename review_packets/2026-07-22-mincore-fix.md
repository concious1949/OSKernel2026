# mincore / Official CAgent Closure — Review Packet

Updated 2026-07-22 23:59 KST.

## Gate verdict

- `sys_mincore` shared fix: accepted.
- LA/RV × `smp=1/8` focused runtime matrix: 36/36 pass.
- Official CAgent F2/G3: LA 10/10 and RV 10/10, accepted.
- Planning progress after G3: 66% complete, 34% remaining (±5 points).
- Next blocker: dual-architecture BuildStorm functional G4.

The percentage is an effort-weighted planning estimate, not an official contest
score.

## Reproducible identities

- Official source: `d69becb811573aa789a788e2940fa5ed8f9388f3`
- QEMU: 9.2.1 (`build-dual`)
- Container: `zhouzhouyi/os-contest:20260510`, used offline
- RV kernel SHA256:
  `6c4cbcb9cd76fc12db7e5b158f49b8bcb26ebee7f71bd9c2b4d81cd5a5af3aca`
- LA kernel SHA256:
  `7edebf99cc7b9fdecce28bb34cf22734b133591caeeb165fc30d31a2335ca3d5`
- Preserved RV LKG SHA256:
  `2eeb3bf0fcd813f2f134f84f9cb931fd9a1143c3646427de6db3f1b943e4f793`
- Preserved LA LKG SHA256:
  `f8dc595152d818cc3788540a23fc719068045a30e5b123eae09f4cda00b3ec2d`

The final evidence reports a successful clean offline dual build.  No
BuildStorm performance change was included in this closure.

## Accepted implementation behavior

`kernel/kernel/src/syscall/mm.rs` no longer returns unconditional resident bits
below a hard 4 GiB boundary.  `sys_mincore` now:

- rejects a null start address;
- returns success for zero length;
- rejects address-range overflow;
- validates each page against the process `MemSet`/VMA coverage;
- uses page-table translation to return resident or non-resident state.

The ET_DYN/static-PIE load-bias behavior used by the working dynamic runtime is
preserved.  Loader, mmap, page-fault, SIGSEGV, and fatal-signal diagnostics are
gated behind `loader_trace_enabled()` so official timing is not polluted.

The no-libc contract source covers mapped/unmapped ranges, alignment,
zero/overflow lengths, invalid vectors, mixed residency, and mappings above
4 GiB.  The working handoff reported Linux reference coverage at 8/10; its raw
reference transcript and hash are not present in the consolidated evidence.
Keep that as an evidence-completeness item for final regression, not as an open
CAgent gate.

## Four-way focused runtime matrix

| Configuration | Result | Group time | Shutdown |
|---|---:|---:|---|
| LA `smp=1` | 9/9 | 16s | normal, code 0 |
| LA `smp=8` | 9/9 | 15s | normal, code 0 |
| RV `smp=1` | 9/9 | 15s | normal, code 0 |
| RV `smp=8` | 9/9 | 20s | normal, code 0 |

Across all 36 tests: no panic, SIGSEGV, SIGILL, or fatal marker.

## Official CAgent evidence

Both runs used the pinned official image and unmodified ten-way concurrent
script with QEMU 9.2.1, `-smp 8 -m 8G`.

| Case | LA | RV |
|---|---:|---:|
| factorial | pass, 3833 ms | pass, 5792 ms |
| date | pass, 4605 ms | pass, 6930 ms |
| network | pass, 6156 ms | pass, 7327 ms |
| cpu | pass, 5023 ms | pass, 6759 ms |
| kernel | pass, 4409 ms | pass, 6307 ms |
| fs-create | pass, 4160 ms | pass, 5194 ms |
| fs-readwrite | pass, 4791 ms | pass, 6547 ms |
| fs-directory | pass, 7797 ms | pass, 10540 ms |
| fs-search | pass, 6165 ms | pass, 7771 ms |
| fs-usage | pass, 4246 ms | pass, 6059 ms |
| **Group** | **10/10, 33s, code 0** | **10/10, 34s, code 0** |

The official `judge_cagent-glibc.py` was rerun read-only against both logs.
Every record has `pass=1`; each judge result reaches its 199.1-point maximum
with the real elapsed times intact.

### Immutable log map

- LA directory:
  `~/oskernel-artifacts/official-cagent-la-20260722/`
- LA serial SHA256:
  `7a75f8f9641aae43c7d040169072e99e898f56d4c4724fa9b595ae3bb9047bfd`
- LA metadata SHA256:
  `2834966159fc224c0f842e3c01636b693e103db52687ef32b67f3eec8b65cb15`
- RV directory:
  `~/oskernel-artifacts/official-cagent-rv-20260722/`
- RV serial SHA256:
  `051cc2ccac9bb76f734ada8950ac5f14753f2c966d7d0c2f3057add0f0f986fd`
- RV metadata SHA256:
  `65a4061e1c3501f24f7aa647ced90910571339016f12b12fb5a93d9fd72a4d3e`
- Consolidated evidence:
  `~/oskernel-artifacts/mincore-fix-evidence-20260722/final-evidence.txt`
- LKG directory: `~/oskernel-artifacts/lkg-kernels-20260722/`

## Shutdown boundary

The CAgent groups themselves finish normally with code 0, and both wrapper
metadata files report `QEMU_STATUS=0`.  The captured serials continue into
unrelated preliminary groups; those later transcripts hit a `splice` timeout
and the container eventually terminates QEMU with signal 15.  Therefore:

- CAgent F2/G3 is green and accepted.
- Full cumulative-suite completion and final shutdown F5 remain open.

This distinction prevents an unrelated later group from erasing valid CAgent
evidence while avoiding a false claim that the entire final regression passed.

## BuildStorm handoff

No BuildStorm implementation or performance work was changed while closing
CAgent.  The latest LA official transcript contains:

```text
BUILDSTORM_TOOLCHAIN fail
BUILDSTORM_MINIBUILD fail
BUILDSTORM_COMPILE mode=multi ok=false rc=127 elapsed_s=2.96 cores=8 bytes=0 arch=loongarch64
```

The RV CAgent capture does not contain a corresponding canonical BuildStorm
section.  The next action is therefore to seal fresh official LA and RV red
baselines against the promoted kernels, isolate the first deterministic
toolchain failure, and make the smallest shared correctness fix.  Functional
acceptance requires toolchain, minibuild, full compile, architecture marker,
artifact size, and shutdown to pass on both architectures before performance
optimization starts.

No commit, push, OJ submission, official-test modification, or result-marker
weakening was performed.
