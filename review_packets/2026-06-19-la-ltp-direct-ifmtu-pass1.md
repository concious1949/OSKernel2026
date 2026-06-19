# 2026-06-19 LA LTP direct if-mtu pass 1

Date: 2026-06-19
Branch: `wip/la-ltp-direct-20260619`
Base: `main` / `e206a190994f3456d9b024aed1e3675b2d3696e2`

## Decision

Do not merge `ae5a826`.

Do not commit the inherited `initproc.rs` watchdog-budget edit that was tested
in the remote clean build worktree. It regressed the direct LA LTP walk: the
full run stalled at the original `if-addr-addlarge.sh` case before any LTP
library `TINFO` output or initproc heartbeat. The edit was reverted from both
the local branch and the remote clean build worktree.

Continue LA-LTP direct work from the clean `main/e206a19` semantics: lexical
walk of regular files under `ltp/testcases/bin`, no `ltp/runtest` manifest
execution.

## Why `ae5a826` Stays Blocked

`review_packets/2026-06-19-ae5a826-merge-gate.md` remains the merge gate.

`ae5a826` switches the LTP runner from the captured official script behavior
to `ltp/runtest/*` manifest semantics. That changes the case set, ordering,
and argv. Its long-tail improvement is therefore not valid evidence for the
official direct-bin-walk path.

## Failed Watchdog Edit Evidence

The uncommitted remote edit changed `command_in_dir()` to arm the child task
budget before `add_user_task_with_cwd()` and then exempt the spawned top-level
task:

```text
set_child_task_budget(task_budget, 0)
add_user_task_with_cwd(...)
set_child_task_budget(task_budget, task_id)
```

Build passed:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/build-direct-watchdogfix-20260619-132547.log
kernel-la sha256 0eca486e0429c1bf7fe7d12d3ac990e6d98dc00d4b95bdd23cc3beac19d8cf08
```

The full/OJ-like LA direct run used a fresh copy of the staged 4G LA image:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-watchdogfix-driver-20260619-132628.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-watchdogfix-20260619-132628.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-watchdogfix-20260619-132628.img
sdcard sha256 d86a488d990715635b1d68802c39f49f05328fef3536c91c4d02e41cb00a12d8
```

Terminal evidence:

```text
RUN LTP CASE if-addr-adddel.sh
FAIL LTP CASE if-addr-adddel.sh : 32
RUN LTP CASE if-addr-addlarge.sh
HARNESS STALL: no console output for 600s
qemu-system-loongarch64: terminating on signal 15 from pid 30 (timeout)
```

No `FAIL LTP CASE if-addr-addlarge.sh`, no `RUN LTP CASE if-mtu-change.sh`,
and no `initproc watchdog: command ... timed out` line appeared.

## Clean Direct Baseline Contrast

The previous faithful LA full direct-bin-walk replay on `main/e206a19`
completed `ltp-glibc`:

```text
/home/yxzhang/oskernel-artifacts/rootcause-20260618/faithful-la-full-7200-driver.log
/home/yxzhang/oskernel-artifacts/rootcause-20260618/faithful-la-full-7200.log
```

Relevant original-name cases crossed cleanly:

```text
RUN LTP CASE if-addr-adddel.sh
FAIL LTP CASE if-addr-adddel.sh : 32
RUN LTP CASE if-addr-addlarge.sh
FAIL LTP CASE if-addr-addlarge.sh : 32
RUN LTP CASE if-mtu-change.sh
FAIL LTP CASE if-mtu-change.sh : 32
initproc ltp: attempted 2840 of 2840 cases, 226 returned 0
```

This excludes `if-addr-addlarge.sh` as a pre-existing direct-baseline wall for
LA `ltp-glibc`. The stall was introduced by, or at least only observed with,
the inherited watchdog-budget edit.

## Reverted State

The local branch is clean:

```text
## wip/la-ltp-direct-20260619
```

The remote clean build worktree is also clean:

```text
/home/yxzhang/oskernel-worktrees/la-ltp-direct-20260619-build
## HEAD (no branch)
```

After reverting the edit, a clean-restored LA build succeeded:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/build-direct-cleanrestore-20260619-151227.log
kernel-la sha256 d5d35fbd450d4f765a073fe1908c07711d8100024a5e66773424b1da3be0927c
kernel-la: ELF 64-bit LSB executable, LoongArch, version 1 (GNU/Linux), statically linked, not stripped
```

## Notes On Targeted Windows

The earlier `ifmtu-window` artifact used hardlinks named
`010_if-addr-addlarge.sh` and `012_if-mtu-change.sh`. That changes `$0` and
`TST_ID`, so it is useful as a diagnostic window only. It must not be cited as
equivalent evidence for the original direct case names.

## Next Work

Start the next direct-bin-walk fix from the reverted baseline. The useful
optimization target remains LA full-run budget reduction and real fast failure
for long-tail hanging cases, not changing LTP enumeration semantics or
committing the failed inherited watchdog edit.
