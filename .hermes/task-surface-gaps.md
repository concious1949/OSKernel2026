# TASK-SURFACE — independent small kernel-surface gaps (batch)

Small, INDEPENDENT, low-risk surface fixes from the TASK-021 OJ catalog. Do them in one run; each
is bounded. Do NOT touch the glibc loader (separate TASK-024), the LTP path, or the cancel/signal
family.

## Gap 1 — iperf `-D` daemon returns ENODEV
`iperf3 -D` fails: "unable to become a daemon: No such device". The daemon() path
(fork -> setsid -> open `/dev/null` -> dup2 onto 0/1/2) returns ENODEV — likely opening `/dev/null`
or the dup2. Make `/dev/null` openable + dup2-able so daemon() succeeds.

## Gap 2 — cyclictest CPU-affinity surface
cyclictest: "request to allocate mask for invalid number: Invalid argument". `sched_getaffinity`
and/or `/sys/devices/system/cpu/online` report a wrong/empty CPU count, so mask allocation fails.
Provide a sane online-cpu surface (at least cpu0) so affinity-mask allocation succeeds.

## Gap 3 — shell `$!` pid bookkeeping
Shell job control: "can't kill pid <N>: No such process" / "kill hackbench: fail". A backgrounded
`&` job's `$!` pid doesn't match the kernel pid space, so kill fails. Align the pid the shell sees
for backgrounded jobs with the real task pid.

## First gate / acceptance
- `make -B all` + basic-4 NON-REGRESSION (rv+la x glibc+musl basic all pass).
- For each gap, a focused repro showing the error is gone (iperf `-D` becomes a daemon; cyclictest
  allocates the mask; a backgrounded job is killable via `$!`).
- WIP -> `wip/TASK-surface`; main ONLY after basic-4 passes. Evidence in `review_packets/`.
- A gap that takes 2 failures -> park THAT gap, continue the others; report. Never weaken harness.
