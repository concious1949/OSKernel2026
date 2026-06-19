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

## Full Lock-Busy Diagnostic Run

A diagnostic-only full/OJ-like LA direct run was launched with temporary
instrumentation in `UserTask::check_wall_deadline()` to log once if a task's
wall deadline expired while `pcb.try_lock()` was busy. This was not a fix and
was removed after the run.

Artifacts:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-lockdiag-driver-20260619-182401.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-lockdiag-20260619-182401.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-lockdiag-20260619-182401.img
```

Run identity:

```text
WORKTREE /home/yxzhang/oskernel-worktrees/la-ltp-direct-20260619-build
HEAD 49486ada15f32e91aaebaa9c7ec25daf7ec4da70
kernel-la sha256 869a5f718488e755e0b311aa0b483ed0e9fc232fe05a21af9a8dbbcabb1c8862
sdcard sha256 d86a488d990715635b1d68802c39f49f05328fef3536c91c4d02e41cb00a12d8
```

The run crossed the previous clean-run memcg wall. The target case took the
normal immediate root-check path:

```text
RUN LTP CASE memcg_memsw_limit_in_bytes_test.sh
memcg_memsw_limit_in_bytes_test 1 TINFO: Running: memcg_memsw_limit_in_bytes_test.sh
sh: can't execute 'id': No such file or directory
memcg_memsw_limit_in_bytes_test 1 TCONF: Must be super/root for this test!
FAIL LTP CASE memcg_memsw_limit_in_bytes_test.sh : 32
```

The next strong signal appeared at `memcg_test_4.sh`. After two kernel
watchdog kills there, the rest of the `ltp-glibc` direct walk began returning
relative-path command lookup failures:

```text
RUN LTP CASE memcg_test_4.sh
sh: can't execute './memcg_test_4': No such file or directory
kill: can't kill pid 38238: No such process
sh: can't execute 'swapoff': No such file or directory
kernel watchdog: task 38244 syscall 35 exceeded wall-clock limit; killed with SIGKILL semantics
kernel watchdog: task 38237 syscall 260 exceeded wall-clock limit; killed with SIGKILL semantics
FAIL LTP CASE memcg_test_4.sh : 124
RUN LTP CASE memcg_usage_in_bytes_test.sh
unknown command: ltp/testcases/bin/memcg_usage_in_bytes_test.sh
FAIL LTP CASE memcg_usage_in_bytes_test.sh : 127
```

The glibc group still finished, and the harness entered `ltp-musl`. Musl did
not inherit the relative lookup failure pattern before the host timeout:

```text
#### OS COMP TEST GROUP END ltp-glibc ####
#### OS COMP TEST GROUP START ltp-musl ####
RUN LTP CASE cpuctl_fj_cpu-hog
qemu-system-loongarch64: terminating on signal 15 from pid 27 (timeout)
HOST_END 2026-06-19T20:05:36+08:00 rc=124
```

Terminal counters:

```text
runs 3037 ret0 264 timeout124 109 kw 93 cmdto 31 diag 0 unknown_rel 1611 memcg_count 1 memcg4_count 1
last RUN LTP CASE cpuctl_fj_cpu-hog
```

Interpretation: the `pcb.try_lock()` skip hypothesis is strongly weakened by
93 kernel watchdog kills and zero `kernel watchdog diag:` lines. The more
useful next hypothesis is that `memcg_test_4.sh` or the watchdog cleanup path
can leave the glibc group's current directory or path-resolution state damaged,
causing the subsequent relative `ltp/testcases/bin/...` lookups to fail as
`127`. This is still diagnostic evidence only; no root-cause fix is identified.

The temporary diagnostic patch was removed from both the local branch and the
remote clean build worktree after the run; both worktrees had clean
`git status --short` output.

## Empty-Path `unlinkat` Fix

The post-`memcg_test_4.sh` relative `unknown command` cascade was traced to
empty-path `rmdir` semantics, not mount state or LTP enumeration.

`memcg_test_4.sh` is a helper script. Under the official direct
`ltp/testcases/bin` lexical walk it receives no manifest argv:

```text
cgroup_version="$1"
mount_point="$2"
test_path="$3"
...
rmdir "$test_path"
```

With `test_path` empty, the kernel accepted `unlinkat(AT_FDCWD, "",
AT_REMOVEDIR)`. `fd_resolve(AT_FDCWD, "")` resolved that empty relative path
to the task cwd, so `rmdir ""` removed `/glibc`. Subsequent direct-bin case
opens under `/glibc/ltp/testcases/bin/...` then failed with `ENOENT` and were
reported as `unknown command`.

RED focused diagnostic:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg4-clean-pathdiag-driver-20260619-204300.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg4-clean-pathdiag-20260619-204300.log
kernel-la sha256 54b6a54d2dd88b22018b1b1cbe87e16b6aa2648c7c13eab1a05ca120ad308e86
source image sha256 fda9d2a49289b772217258f2fc95df8f03cfa25f16f92885c8a21bcbce5259c9
```

Key RED signal:

```text
RUN LTP CASE memcg_test_4.sh
sh: can't execute './memcg_test_4': No such file or directory
kill: can't kill pid 9: No such process
sh: can't execute 'swapoff': No such file or directory
[ERROR] <lwext4_rust::file:72> ext4_fopen: /glibc/ltp/testcases/bin/memcg_test_4.sh, rc = 2
sh: read error: No such file or directory
FAIL LTP CASE memcg_test_4.sh : 0
RUN LTP CASE memcg_usage_in_bytes_test.sh
initproc diag: open failed for /glibc/ltp/testcases/bin/memcg_usage_in_bytes_test.sh err ENOENT mounts ["/", "/dev", "/bin", "/tmp", "/dev/shm", "/etc", "/home", "/var", "/proc"]
initproc diag: component /glibc open failed dir_err ENOENT file_err ENOENT
unknown command: ltp/testcases/bin/memcg_usage_in_bytes_test.sh
FAIL LTP CASE memcg_usage_in_bytes_test.sh : 127
```

The real fix is intentionally narrow: `sys_unlinkat` still rejects invalid
flags first, then returns `ENOENT` for an empty pathname. `unlinkat` has no
`AT_EMPTY_PATH`; only `AT_REMOVEDIR` is valid here. This matches existing
empty-path handling in `sys_lchown` and `sys_fchmodat`.

Build evidence after the fix:

```text
kernel-la sha256 7b78e53948585ac770c229d77b935c2b80b8665e2f60baefd97a245fb5299ffa
kernel-rv sha256 73f9b029ae4883be0324b23abf3df3290ed1bcc7c42bb7195511997ba0003fa6
```

The GREEN focused run used a regenerated clean 512M ext4 focused image, then a
disposable copy for QEMU:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg4-clean-regenerated-20260619-204246.img
7b9a2d6eb51766e2ff70153b14951ae3b7b8fd58e91d800ce6f2f16d2a5c7bdd

/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg4-empty-unlink-fix-driver-20260619-204342.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg4-empty-unlink-fix-20260619-204342.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-ltp-memcg4-empty-unlink-fix-run-20260619-204342.img
```

Key GREEN signal:

```text
RUN LTP CASE memcg_test_4.sh
sh: can't execute './memcg_test_4': No such file or directory
kill: can't kill pid 9: No such process
sh: can't execute 'swapoff': No such file or directory
rmdir: '': No such file or directory
FAIL LTP CASE memcg_test_4.sh : 1
RUN LTP CASE memcg_usage_in_bytes_test.sh
sh: cgroup_lib.sh: No such file or directory
sh: can't execute 'tst_kvcmp': No such file or directory
sh: can't execute 'tst_run': No such file or directory
FAIL LTP CASE memcg_usage_in_bytes_test.sh : 127
RUN LTP CASE memcg_use_hierarchy_test.sh
sh: cgroup_lib.sh: No such file or directory
sh: can't execute 'tst_kvcmp': No such file or directory
sh: can't execute 'tst_run': No such file or directory
FAIL LTP CASE memcg_use_hierarchy_test.sh : 127
RUN LTP CASE memcmp01
memcmp01.c:100: TPASS: Test passed
```

Focused counters from the GREEN log:

```text
unknown_command=0
glibc_enoent_diag=0
rmdir_empty_enoent=1
PASS: LoongArch ltp-glibc markers and real basic case output found
RUN_END 2026-06-19T20:44:22+08:00 rc=0
```

The old focused image
`la-ltp-memcg4-clean-20260619-204200.img` was mutated by the RED diagnostic
QEMU run and later failed `debugfs` bitmap checks, so it must not be reused as
a pristine baseline. Use the regenerated image above, or regenerate from
`memcg4-rootfs-20260619-204200/rootfs`, for future focused checks.

### Post-Fix Regression Gates

Fresh basic two-group gates were rerun after the empty-path `unlinkat` fix:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/basic-rv-twogroup-empty-unlink-fix-20260619-210545.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/basic-la-twogroup-empty-unlink-fix-20260619-210545.log

RISC-V:
kernel-rv sha256 73f9b029ae4883be0324b23abf3df3290ed1bcc7c42bb7195511997ba0003fa6
image sha256 ff5c1108f787237a42fa32041286d66a82bb3f081268932f1cbeb1a3644f4237
basic-glibc finished in 3s (exited, code 0)
basic-musl finished in 3s (exited, code 0)
PASS: RISC-V basic-glibc,basic-musl markers and real basic case output found
RUN_END 2026-06-19T21:06:00+08:00 rc=0

LoongArch:
kernel-la sha256 7b78e53948585ac770c229d77b935c2b80b8665e2f60baefd97a245fb5299ffa
image sha256 a3f2c18bef757f82956e86d81bae405a0ccae7baca1320439b001d228e8874b7
basic-glibc finished in 4s (exited, code 0)
basic-musl finished in 4s (exited, code 0)
PASS: LoongArch basic-glibc,basic-musl markers and real basic case output found
RUN_END 2026-06-19T21:06:15+08:00 rc=0
```

Fresh targeted BusyBox musl gates were rerun from disposable repaired/pruned
copies of the staged 4G images, leaving the official `/musl/busybox_testcode.sh`
and BusyBox payload intact:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/rv-busybox-musl-empty-unlink-fix-driver-20260619-211002.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/rv-busybox-musl-empty-unlink-fix-20260619-211002.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-busybox-musl-empty-unlink-fix-driver-20260619-211002.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/la-busybox-musl-empty-unlink-fix-20260619-211002.log

RISC-V:
source image sha256 e7fdcf94d39ed39c547d076ea37369b5356414bdcf1e0a1c72c5ba294288ce71
pruned image sha256 e2a2b9272c1cb31aa226238f58af44d26e88d0466d199b4066838f372463d655
SUMMARY total=55 success=55 fail=0
PASS: RISC-V busybox-musl markers and real basic case output found
HOST_END 2026-06-19T21:12:10+08:00 rc=0

LoongArch:
source image sha256 d86a488d990715635b1d68802c39f49f05328fef3536c91c4d02e41cb00a12d8
pruned image sha256 595101cfce99855c502fff9ed87c12c7dc960db25d06129c2979db2775e9e2e9
SUMMARY total=55 success=54 fail=1
testcase busybox sh -c 'sleep 5' & ./busybox kill $! fail
PASS: LoongArch busybox-musl markers and real basic case output found
HOST_END 2026-06-19T21:14:37+08:00 rc=0
```

Partial full/OJ-like LA calibration after the fix was launched on a fresh copy
of the staged 4G LA image, but manually stopped before LTP after it stayed in
`libcbench-musl` with watchdog heartbeats through 510s. This is not a full
gate and not evidence about the LTP long tail:

```text
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-empty-unlink-fix-driver-20260619-204732.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-empty-unlink-fix-20260619-204732.log
/home/yxzhang/oskernel-artifacts/la-ltp-direct-20260619/full-la-direct-empty-unlink-fix-20260619-204732.img

RUN_START 2026-06-19T20:47:40+08:00
kernel-la sha256 7b78e53948585ac770c229d77b935c2b80b8665e2f60baefd97a245fb5299ffa
source image sha256 d86a488d990715635b1d68802c39f49f05328fef3536c91c4d02e41cb00a12d8

#### OS COMP TEST GROUP END libcbench-glibc ####
initproc watchdog: group libcbench-glibc finished in 60s (timed-out)
#### OS COMP TEST GROUP START libcbench-musl ####
b_malloc_thread_stress (0)
initproc watchdog: group libcbench-musl still running at 510s
```

## Notes On Targeted Windows

The earlier `ifmtu-window` artifact used hardlinks named
`010_if-addr-addlarge.sh` and `012_if-mtu-change.sh`. That changes `$0` and
`TST_ID`, so it is useful as a diagnostic window only. It must not be cited as
equivalent evidence for the original direct case names.

## Next Work

Run a full/OJ-like LA direct calibration with the empty-path `unlinkat` fix to
measure the remaining long-tail blockers. Continue to preserve direct
`ltp/testcases/bin` lexical walk semantics; do not switch to `ltp/runtest`, do
not cite `.ltp_case_limit` as success evidence, and do not resurrect the failed
inherited watchdog edit.
