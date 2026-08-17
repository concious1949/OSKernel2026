# Project Goal

Updated 2026-08-11 for the `final-2026` final round.

## Active Goal

Turn the submitted C11 trial at
`c3c8c4da758d05fde9700f8e7bd1db7f97651372` into an evidence-backed final
candidate for both RISC-V64 and LoongArch64 without sacrificing correctness,
test integrity, or reproducibility.

The repository must:

- build offline through root `make all` and emit real `kernel-rv` and
  `kernel-la` ELF files;
- run the unmodified official `final-2026` tests with their real markers,
  clocks, concurrency, and 3,000-second platform limit;
- pass BuildStorm and all ten CAgent glibc cases on both architectures;
- preserve exact source, image, container, QEMU, command, and result provenance;
- remain ready for the VisionFive 2 and LoongArch 2K1000LA board gates when
  those assets and machines are available;
- keep Git history, AI disclosure, third-party attribution, and licenses
  reviewable.

## Current Checkpoint

C11 production kernels RV `5528790d…` and LA `e3004499…` were built feature-off
from the frozen 177-file kernel manifest. The storage-contract target group is
GREEN once per architecture. RV short-core passed every prior archive failure
point but did not finish before its diagnostic 2,400-second timeout, so it is
PROGRESS-GREEN/TIME-RED rather than accepted.

The single C11 OJ trial is submitted and its result is pending. `main` stays
frozen at `c3c8c4da`; development continues from that commit on `dev/*` only.
No automatic OJ retry is permitted.

## Completion Definition

Pre-board completion requires all of the following:

1. Offline dual-architecture clean build from the exact candidate snapshot.
2. Official QEMU 9.2.1 RV, LA1, and LA2 runs with required completion markers
   inside the exact 3,000-second limit.
3. CAgent 10/10 on RV and LA and successful BuildStorm artifact validation.
4. Clean shutdown or a precisely recorded fatal result; no timeout relabeled as
   success.
5. A frozen source manifest tied to the tested Git commit and produced kernels.
6. Human-authorized promotion to GitLab `main` and one-shot OJ submission.
7. Physical-board execution when the organizers release the cases and hardware.

`PLAN.md` owns the live gate dashboard and next action. Detailed evidence lives
in the packet routed by `review_packets/README.md`.

## Historical Preliminary Goal

The 2026-06-30 preliminary submission goal was completed at commit `31db380`
with recorded score `1849.97`. That result remains valid history but does not
satisfy any `final-2026` acceptance gate.
