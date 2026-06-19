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

## Fresh Clean Build And Gate Evidence

A fresh clean remote build was run after the watchdog edit was rejected, still
from the clean detached worktree:

```text
/home/yxzhang/oskernel-worktrees/la-ltp-direct-20260619-build
HEAD 49486ada15f32e91aaebaa9c7ec25daf7ec4da70
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/clean-build-all-direct-20260619-151934.log
RUN_START 2026-06-19T15:19:34+08:00
RUN_END 2026-06-19T15:20:22+08:00
```

The build completed successfully:

```text
kernel-rv: ELF 64-bit LSB executable, UCB RISC-V, RVC, soft-float ABI, version 1 (GNU/Linux), statically linked, not stripped
kernel-la: ELF 64-bit LSB executable, LoongArch, version 1 (GNU/Linux), statically linked, not stripped
  Flags:                             0x1, RVC, soft-float ABI
c085e4c6c9a770316422dd317d9c6196f312e687642610c6db0333ec6c6a6a06  kernel-rv
d5d35fbd450d4f765a073fe1908c07711d8100024a5e66773424b1da3be0927c  kernel-la
```

The Docker image was still the official contest image, with the known local
QEMU caveat:

```text
zhouzhouyi/os-contest:20260510
sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac
QEMU emulator version 10.0.2
WARN: contest README records QEMU 9.2.1; this executable differs.
```

### Basic two-group gate

The repo-root quick images were not present in the clean detached worktree, so
the basic gate used disposable 96M nested images built from the clean worktree's
captured `basic_testcode.sh` and the existing `.m0-baselines` testcase payloads.
The scripts were stamped as `basic-glibc` and `basic-musl` so the guest actually
ran both basic groups instead of the legacy single `basic` marker path.

Logs:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/basic-rv-twogroup-gate-20260619-152935.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/basic-la-twogroup-gate-20260619-152935.log
```

Results:

```text
RISC-V:
#### OS COMP TEST GROUP START basic-glibc ####
#### OS COMP TEST GROUP END basic-glibc ####
initproc watchdog: group basic-glibc finished in 3s (exited, code 0)
#### OS COMP TEST GROUP START basic-musl ####
#### OS COMP TEST GROUP END basic-musl ####
initproc watchdog: group basic-musl finished in 3s (exited, code 0)
PASS: RISC-V basic-glibc,basic-musl markers and real basic case output found

LoongArch:
#### OS COMP TEST GROUP START basic-glibc ####
#### OS COMP TEST GROUP END basic-glibc ####
initproc watchdog: group basic-glibc finished in 4s (exited, code 0)
#### OS COMP TEST GROUP START basic-musl ####
#### OS COMP TEST GROUP END basic-musl ####
initproc watchdog: group basic-musl finished in 4s (exited, code 0)
PASS: LoongArch basic-glibc,basic-musl markers and real basic case output found
```

An earlier generated-image attempt is intentionally not cited as a gate:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/basic-rv-gate-20260619-152621.log
```

It built a nested image via the existing `build_basic_test_image` helper, but
the helper stamped both nested scripts with the legacy `basic` marker. The guest
therefore ran one legacy `basic` group and the harness correctly failed when
asked for `basic-glibc,basic-musl`.

### BusyBox musl targeted gate

Targeted BusyBox musl gates used fresh disposable copies of the staged 4G
images. Only non-target `*_testcode.sh` scripts were pruned from each copy,
leaving the official `/musl/busybox_testcode.sh`, `/musl/busybox_cmd.txt`, and
payload tree intact. This is targeted evidence, not a full/OJ-like run.

Logs:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/rv-busybox-musl-current-driver-20260619-153316.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/rv-busybox-musl-current-20260619-153316.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-busybox-musl-current-driver-20260619-153316.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-busybox-musl-current-20260619-153316.log
```

Source image hashes:

```text
e7fdcf94d39ed39c547d076ea37369b5356414bdcf1e0a1c72c5ba294288ce71  /home/yxzhang/oscomp-sdcard/sdcard-rv.img
d86a488d990715635b1d68802c39f49f05328fef3536c91c4d02e41cb00a12d8  /home/yxzhang/oscomp-sdcard/sdcard-la.img
```

Disposable image hashes after pruning:

```text
1bc26b13f0a5a2392536dbda3c72ad9adde572c261ef0d2c19abe3a12ed66b25  /home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/rv-busybox-musl-current-20260619-153316.img
aae27b77e7da67cd00da54233f70c487d04bf3bcac9b2a7ccfc3fd6d32c400d5  /home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-busybox-musl-current-20260619-153316.img
```

Results:

```text
RISC-V:
SUMMARY total=55 success=55 fail=0
initproc watchdog: group busybox-musl finished in 27s (exited, code 0)
PASS: RISC-V busybox-musl markers and real basic case output found

LoongArch:
SUMMARY total=55 success=54 fail=1
testcase busybox sh -c 'sleep 5' & ./busybox kill $! fail
initproc watchdog: group busybox-musl finished in 50s (exited, code 0)
PASS: LoongArch busybox-musl markers and real basic case output found
```

This matches the expected targeted non-regression shape from the previous
BusyBox budget packet: RV `55/55`; LA `54/55` with the historical kill-line
failure.

## Fresh Full LA Direct Calibration

A fresh full/OJ-like LA direct-bin-walk run was launched from the clean
detached build worktree after the watchdog edit was rejected:

```text
/home/yxzhang/oskernel-worktrees/la-ltp-direct-20260619-build
HEAD 49486ada15f32e91aaebaa9c7ec25daf7ec4da70
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-current-driver-20260619-154415.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-current-20260619-154415.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-current-20260619-154415.img
```

The run used a fresh copy of the staged 4G LA image:

```text
/home/yxzhang/oscomp-sdcard/sdcard-la.img
d86a488d990715635b1d68802c39f49f05328fef3536c91c4d02e41cb00a12d8
```

The driver used direct clean initproc semantics with
`EXPECTED_GROUPS=...ltp-glibc,ltp-musl`, `TIMEOUT_SECONDS=7800`, and
`STALL_TIMEOUT_SECONDS=600`. It ended by stall detection:

```text
HOST_END 2026-06-19T17:24:51+08:00 rc=7
HARNESS STALL: no console output for 600s
qemu-system-loongarch64: terminating on signal 15 from pid 27 (timeout)
```

Unlike the rejected watchdog edit, this clean full run crossed the original
if-mtu window under the official direct case names:

```text
RUN LTP CASE if-addr-adddel.sh
FAIL LTP CASE if-addr-adddel.sh : 32
RUN LTP CASE if-addr-addlarge.sh
FAIL LTP CASE if-addr-addlarge.sh : 32
RUN LTP CASE if-lib.sh
FAIL LTP CASE if-lib.sh : 36
RUN LTP CASE if-mtu-change.sh
FAIL LTP CASE if-mtu-change.sh : 32
```

The current direct-run wall is later:

```text
RUN LTP CASE memcg_memsw_limit_in_bytes_test.sh
HARNESS STALL: no console output for 600s
qemu-system-loongarch64: terminating on signal 15 from pid 27 (timeout)
```

Counters at the terminal point:

```text
runs 1216
returned0 225
timeout124 92
last RUN LTP CASE memcg_memsw_limit_in_bytes_test.sh
```

This satisfies the targeted if-mtu requirement for the current clean direct
branch. The next real direct-bin-walk blocker is the
`memcg_memsw_limit_in_bytes_test.sh` stall/no-output behavior. That must be
investigated as a root-cause problem in the direct runner or kernel behavior,
not by changing LTP enumeration semantics.

## Memcg Stall Diagnostics

The stalled full run stopped before the target case emitted its usual LTP
library banner:

```text
RUN LTP CASE memcg_memsw_limit_in_bytes_test.sh
HARNESS STALL: no console output for 600s
qemu-system-loongarch64: terminating on signal 15 from pid 27 (timeout)
```

The target script and helper chain in the stalled image are the standard LTP
shell path:

```text
/glibc/ltp/testcases/bin/memcg_memsw_limit_in_bytes_test.sh
/glibc/ltp/testcases/bin/memcg_lib.sh
```

`memcg_lib.sh` sets `TST_NEEDS_ROOT=1`, `TST_NEEDS_TMPDIR=1`,
`TST_NEEDS_CHECKPOINTS=1`, and `TST_NEEDS_CMDS="killall find kill"`. Earlier
memcg shell cases in the same full run exited through the root check because
`id` is not present:

```text
memcg_limit_in_bytes 1 TINFO: Running: memcg_limit_in_bytes.sh
sh: can't execute 'id': No such file or directory
memcg_limit_in_bytes 1 TCONF: Must be super/root for this test!
FAIL LTP CASE memcg_limit_in_bytes.sh : 32
```

Four bounded diagnostic windows were then run from clean detached
`49486ada15f32e91aaebaa9c7ec25daf7ec4da70` with the same clean `kernel-la`
hash `d5d35fbd450d4f765a073fe1908c07711d8100024a5e66773424b1da3be0927c`.
All preserved original target basename
`memcg_memsw_limit_in_bytes_test.sh`; none used `ltp/runtest` or
`.ltp_case_limit`. The pruned images are diagnostic-only because non-target
case files and non-target group scripts were removed to make the windows
tractable.

Target/helper-only from a fresh staged image:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-direct-diagnostic-driver-20260619-174048.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-direct-diagnostic-20260619-174048.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-direct-diagnostic-20260619-173850.img
7ea79c67ac187770b923992fc7956f43816604d2869a96e56b1555f86ecc77d8
```

`meltdown` through the memcg target:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-meltdown-driver-20260619-174729.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-meltdown-20260619-174729.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-meltdown-diagnostic-20260619-174535.img
0e1e0689c9dc849b173c73de3fd1e9999c2cce691ae9f40a6f8bd581cefb746e
```

`mcast-*` through the memcg target:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-mcast-driver-20260619-175209.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-mcast-20260619-175209.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-mcast-diagnostic-20260619-175004.img
e21661ad8cbe39d24d65def99436f4057e82325cd7aee3a923a7b61c6a500837
```

Target/helper-only from the post-stall full-run image:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-poststall-target-driver-20260619-175741.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-poststall-target-20260619-175741.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-poststall-target-diagnostic-20260619-175541.img
547f32ad93aafb48b4dcd9d301bd917afc39142cd49a121f72744f70d0377059
```

In all four runs, the target case took the normal immediate root-check path:

```text
RUN LTP CASE memcg_memsw_limit_in_bytes_test.sh
memcg_memsw_limit_in_bytes_test 1 TINFO: Running: memcg_memsw_limit_in_bytes_test.sh
memcg_memsw_limit_in_bytes_test 1 TCONF: Must be super/root for this test!
FAIL LTP CASE memcg_memsw_limit_in_bytes_test.sh : 32
```

A wider diagnostic window covering the full log's case-1160-to-1216 tail also
cleared the target case before later stalling at `tst_net.sh`:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-1160-driver-20260619-180244.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-1160-20260619-180244.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg-window-1160-diagnostic-20260619-180047.img
8d705134c83523d70439e707fd6e3f037b79e329649db536743cb899c444e864

RUN LTP CASE memcg_memsw_limit_in_bytes_test.sh
memcg_memsw_limit_in_bytes_test 1 TINFO: Running: memcg_memsw_limit_in_bytes_test.sh
memcg_memsw_limit_in_bytes_test 1 TCONF: Must be super/root for this test!
FAIL LTP CASE memcg_memsw_limit_in_bytes_test.sh : 32
RUN LTP CASE tst_net.sh
HARNESS STALL: no console output for 240s
```

Current interpretation: the full-run wall is not a deterministic failure of
`memcg_memsw_limit_in_bytes_test.sh`, not caused by persistent filesystem state
left in the post-stall image, and not reproduced by the immediate
mcast/memory/memcg tail. It requires earlier full-run runtime state, or it is a
rare long-run scheduling/watchdog failure. Do not commit a kernel or harness
fix for this until a reproduction captures the actual state at the stall
boundary.

## Notes On Targeted Windows

The earlier `ifmtu-window` artifact used hardlinks named
`010_if-addr-addlarge.sh` and `012_if-mtu-change.sh`. That changes `$0` and
`TST_ID`, so it is useful as a diagnostic window only. It must not be cited as
equivalent evidence for the original direct case names.

## Next Work

Start the next direct-bin-walk fix from the reverted baseline. The useful
optimization target is now a focused reproduction of
`memcg_memsw_limit_in_bytes_test.sh` and real fast failure for long-tail
hanging cases, not changing LTP enumeration semantics or committing the failed
inherited watchdog edit.
