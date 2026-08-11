# C7 SA_SIGINFO focused red evidence (2026-08-06)

Deterministic red for the SA_SIGINFO / rt_sigframe ABI on the current
kernel (the exact kernel that produced the official RV BuildStorm crash).

## Kernels under test (trusted build, pinned container, offline)

- RV: `d1131f206928197f5fcfa24ec540ca1889606b10cbd5df96fb37fab442818997`
  (identical to the official `official-rv1-c6-20260805T040120Z` run kernel)
- LA: `50d176b985dc8f97035b783420ebfcccb6e94cf269b9c94dcb8aa2d975a462df`

## Test

`harness/final-2026/siginfo-test.c` (musl-static, self-pinned kernel-ABI
structs), three forked sub-tests with bounded parent waits. Injected per
`install-siginfo-test{-rv,}.debugfs`. Expected markers:
`SINFO test=<name> status=OK/FAIL`, aggregate `SINFO status=FAIL failures=N`.

## Injection method (important, learned the hard way)

The official images ship with a pending ext4 journal (`needs_recovery`). The
guest kernel replays that journal at mount, which REVERTS debugfs-written
inodes (the journal holds the pre-injection state) — injected binaries then
read as zero-length or as their original content. The proven sequence:

1. `cp sdcard-{rv,la}-pub.img <copy>; chmod u+w <copy>`
2. `e2fsck -fy <copy>` on the PRISTINE copy (clears the journal)
3. Container debugfs: `rm` + `write` + `set_inode_field` (install script)
4. Boot (QEMU `-snapshot`; the guest's own writes never touch the image)

Without step 2, every debugfs-written inode is reverted at guest mount.
Do NOT run e2fsck after injection (it replays the journal and clears
debugfs-created entries).

## Results (QEMU 9.2.1, 8 GiB, `-smp 8`, official images)

RV (`rv-serial.log`):

```
#### OS COMP TEST GROUP START buildstorm ####
SINFO begin pid=3
[SIGSEGV] task=4 exe=/glibc/siginfo-test-rv pc=0x200006d0 fault_addr=0x40000000 sp=0x7ffffbd0
SINFO test=fault-siginfo status=FAIL detail=exit 81
SINFO test=kill-canary status=FAIL detail=exit 81
SINFO test=mask-reraise status=FAIL detail=exit 83
SINFO status=FAIL failures=3
initproc watchdog: group buildstorm finished in 0s (exited, code 0)
```

LA (`la-serial.log`): same shape, `fault_addr=0x40000000`,
`SINFO status=FAIL failures=3`.

Both exits: group END printed, watchdog clean; RV qemu-status 124 after the
image moved into its next group (known lifecycle), LA qemu-status 0.

## Interpretation

- `fault-siginfo` FAIL (child exit 81): SA_SIGINFO handler received
  `a1 == NULL` (`user/signal.rs:133` hardcodes ARG1=0) — the null-siginfo
  dereference that drove the official rust-ar SIGSEGV recursion
  (`fault_addr=0x10` = si_addr field of a NULL siginfo_t).
- `kill-canary` FAIL (exit 81): same NULL a1 for kill-delivered signals.
- `mask-reraise` FAIL (exit 83): re-raise delivered NESTED inside the first
  handler (max depth 2) — the handler mask is replaced by `sa_mask`
  (`user/signal.rs:128`) instead of `old | sa_mask | {current signal}`.
- The deliberate fault at `0x40000000` was delivered on both arches, proving
  the trap→signal→handler path itself works; only the ABI payload is broken.

## Regression evidence (Gate 3)

- LA (C7 kernel `63bbdd77c6…`, `regression/la-serial.log`): all four
  contracts GREEN — `FUTEXLW status=OK failures=0`, `DMAWS status=OK
  failures=0`, `SIGTST status=OK failures=0` (all 8 sigill subtests incl.
  blocked-fault), `SIGPP status=OK failures=0`.
- RV (C7 kernel `6c55ed390c…`): futex + dma + sigpp GREEN (`reg-rv2` log:
  FUTEXLW/DMAWS OK; `rv-sigpp-serial.log`: `SIGPP status=OK failures=0`).
  sigill blocked-fault subtest triggers a kernel panic
  (`executor.rs:288 current_task()` unwrap of a None core slot) — **proven
  pre-existing**: the pre-C7 baseline kernel (`regression/rv-sigill-prec7-
  baseline.log`, kernel built from the reverted tree) panics identically,
  earlier in the sequence. The 5 sigill subtests that execute before the
  baseline panic all pass on the C7 kernel (default-fault, default-kill,
  custom-fault, custom-kill, ignored-kill). The C6 candidate was never
  exercised by sigill before; this is a separate RV finding, out of C7 scope.

## First fault pc=0x68466 A/B (prescribed fallback, complete)

The C7 fix eliminated the recursion; the pre-existing FIRST fault remains
and is now the sole blocker (`BUILDSTORM_COMPILE ok=false rc=1`). Faithful
focused repro (untimed tg-xtask + timed cargo xtask build): CRASHES
identically at `-smp 8` AND `-smp 1` (same pc=0x68466, sp=0x7fffe700) →
**NOT a cross-hart TLB issue** (prescribed A/B verdict). Standalone prebuild
runs pass even after churn. Forensics: rust-ar is a dynamic glibc PIE;
0x68466 is inside .data.rel.ro — a call through an unrelocated link-time
function pointer; the glibc loader's RELATIVE relocation writes miss under
the xtask process tree. All audited PTE-mutation paths bump the epoch
(C6-local-flush), so the simple stale-TLB hypothesis fails at SMP=1 — the
mechanism is in the exec/loader interplay (new investigation, out of C7).
Evidence: `first-fault-ab/` in this packet.
