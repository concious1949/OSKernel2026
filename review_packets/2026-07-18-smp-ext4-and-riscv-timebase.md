# Final-2026 SMP EXT4 and RISC-V timebase packet

Date: 2026-07-18 KST

## Scope

This packet records two correctness defects exposed after enabling all eight
QEMU harts.  The CAgent script used here is a public-contract proxy because the
official final scripts, judge, and disk images have not yet been published.
QEMU 10.0.2 evidence remains diagnostic until repeated on the required 9.2.1.

## SMP EXT4 red case

- The same RV kernel/image completed all ten proxy cases on `-smp 1` in 19s.
- `-smp 2` failed twice and `-smp 8` repeatedly hung at different filesystem
  commands before the group watchdog fired.
- GDB on a live two-hart hang found one hart in
  `ext4_bcache_find_get -> ext4_bcache_alloc` and the other in
  `ext4_bcache_free`, both below `ext4_generic_open2`.
- `Ext4FileWrapper` had only a per-object mutex.  Different files therefore
  entered the same lwext4 mount, bcache, and mutable block-device cursor at the
  same time.  The adapter had left lwext4's lock callbacks unset and never
  called `ext4_mount_setup_locks`.

## SMP EXT4 fix and green evidence

`vendor/lwext4_rust-0.2.0/src/blockdev.rs` now supplies Acquire/Release
`AtomicBool` callbacks through lwext4's own `ext4_lock` interface and registers
them immediately after mount, before recovery and journal startup.  The vendor
checksum metadata was updated so hidden-filter reconstruction verifies the
modified source.

Green logs in `/home/yxzhang/oskernel-final-2026-artifacts`:

- `cagent-smoke-rv-ext4lock-timer-{1,2}.log`: mainline RV 10/10, 31s, exit 0.
- `fslock-audit-rv-smp8-run{1,2}.log`: independent isolated fix, 10/10.
- `cagent-smoke-la-ext4lock-2.log`: LA 10/10, 25s, exit 0; image fsck clean.

The lock serializes only calls into the single lwext4 mount.  It does not
serialize the executor or user computation, so process-level SMP remains
available for BuildStorm.

## RISC-V timebase red case

`polyhal` used 12,500,000 Hz for both tick conversion and SBI timer deadlines.
The QEMU 9.2.1 virt source, QEMU 10.0.2 OpenSBI output, and runtime FDT all use
10,000,000 Hz.  Consequently guest elapsed time advanced at 0.8x wall time and
all Duration-based deadlines fired after 1.25x their stated wall duration.
This affected uptime, sleeps, poll/futex timeouts, watchdogs, and honest
BuildStorm timing.

## RISC-V timebase fix and remaining proof

`vendor/polyhal-0.4.0/src/components/timer/riscv64.rs` now lazily reads and
caches the non-zero `/cpus/timebase-frequency` property.  `get_freq` and
`set_next_timer` use the same value.  This also avoids a QEMU-only constant on
JH7110 and other firmware-described RISC-V platforms.

A fresh export with no hidden path and no submitted `.a`/`.7z` rebuilt both
ELF kernels offline after both fixes at:
`/home/yxzhang/oskernel-final-filtered-current.zMMf2S`.

## RISC-V host-monotonic A/B evidence

The independent A/B used two source snapshots under
`/home/yxzhang/oskernel-timer-audit-20260718T122345CST`: `before` restored only
the old 12,500,000 Hz timer implementation, while `after` retained the FDT
fix.  Both snapshots were force-rebuilt offline with:

```text
docker run --rm --network none \
  -v <before-or-after-source>:/workspace -w /workspace \
  zhouzhouyi/os-contest:20260510 make -B kernel-rv
```

A static RISC-V guest program bracketed a six-second `nanosleep` with
`CLOCK_MONOTONIC` markers.  The host runner timestamped receipt of the same
START and END markers with `time.monotonic_ns()`.  Runs were interleaved and
strictly serial in this order: before 1, after 1, before 2, after 2.  Every run
exited zero without timeout.  OpenSBI reported
`Platform Timer Device : aclint-mtimer @ 10000000Hz` in all four logs.

| Variant | Run | Host marker delta (s) | Guest delta (s) | Host / requested | Host / guest |
| --- | ---: | ---: | ---: | ---: | ---: |
| before | 1 | 7.503135841 | 6.004268960 | 1.250522640 | 1.249633534 |
| before | 2 | 7.503204596 | 6.004305760 | 1.250534099 | 1.249637326 |
| after | 1 | 6.003442837 | 6.005700600 | 1.000573806 | 0.999624063 |
| after | 2 | 6.003318936 | 6.005759700 | 1.000553156 | 0.999593596 |

For two samples per variant, mean +/- sample standard deviation is:

- before: host `7.503170219 +/- 0.000048617 s`, guest
  `6.004287360 +/- 0.000026022 s`, and host/request
  `1.250528370 +/- 0.000008103`;
- after: host `6.003380887 +/- 0.000087611 s`, guest
  `6.005730150 +/- 0.000041790 s`, and host/request
  `1.000563481 +/- 0.000014602`.

The before/after mean host-time ratio is `1.249824118`; the fix removes
`19.9887419%` of the old wall time for this sleep.  Thus the old constant's
predicted 1.25x wall-time dilation is reproduced, while the FDT fix returns the
host ratio to approximately 1.0x.  This closes the diagnostic A/B gate.  The
container currently supplies QEMU 10.0.2, so QEMU 9.2.1 parity remains a
separate acceptance gate.

The exact four reproduction entry points are:

```text
python3 /home/yxzhang/oskernel-final-2026-artifacts/timer-wall-audit-20260718T122345CST/run_timer_wall.py before 1
python3 /home/yxzhang/oskernel-final-2026-artifacts/timer-wall-audit-20260718T122345CST/run_timer_wall.py after 1
python3 /home/yxzhang/oskernel-final-2026-artifacts/timer-wall-audit-20260718T122345CST/run_timer_wall.py before 2
python3 /home/yxzhang/oskernel-final-2026-artifacts/timer-wall-audit-20260718T122345CST/run_timer_wall.py after 2
```

Each per-run JSON records the complete immutable Docker/QEMU argument array,
including `--network none`, `-machine virt`, `-m 1G`, `-smp 1`, the raw
virtio-blk image, `-no-reboot`, `-rtc base=utc`, and `-snapshot`.

Evidence root:
`/home/yxzhang/oskernel-final-2026-artifacts/timer-wall-audit-20260718T122345CST`.

- Serial logs and structured records: `{before,after}-run{1,2}.{log,json}`.
- Aggregate data, exact commands, and paths: `summary.json`.
- Offline build logs: `build-before.log` and `build-after.log`.
- Expected first before-build checksum rejection, retained as red evidence:
  `build-before-checksum-red.log`.
- Guest and host instrumentation: `timer-wall-repro-rv`,
  `timer_testcode.sh`, and `run_timer_wall.py`.

SHA-256 identity list:

- before timer source:
  `ef135c9004031b967e0ffc3aa9c85cca8196d15824c9f2684456e368fee9fcfd`;
- after timer source:
  `7757e9d8cf4b7e82f04b82ebd0802dd681288d48a5734f349c405dfd4797e266`;
- before `kernel-rv`:
  `d45b67386ab86416168546aab7d226a8efecd2e927d8ee8573ff52cfce388073`;
- after `kernel-rv`:
  `7c73df3004a3add84bcc9adfa1174e3772d3d7d27e2781ecfc325c9698e514a3`;
- static guest marker binary:
  `7159eed2111d9967a468bd45ab85ef0c1e323184c09b8cef4198f5b4e4905c3e`;
- guest test script:
  `9987a54bcadbadd89ded9c4d6152860aae0f4d003a317cdfbc546aad7abb3cc9`;
- host runner:
  `f19e86a5a789b5ff4c01b103e8b55c78cb8622566a90b2c6e178191dd10f6c1a`.

Evidence-file SHA-256 list:

| Artifact | SHA-256 |
| --- | --- |
| `before-run1.log` | `d22c25b16a159406db864dae91be1b924ad1f649fc2663c0491b2f9ba7ea8f14` |
| `before-run1.json` | `b7a71f433b82a05535f89219b309969aecfb0dfbf63bbe5dd0b21389c034945d` |
| `before-run2.log` | `54eb28d2cfcf4a64b09d55c20cbc35f0c35af671e866e36b3cb812e425ad62a9` |
| `before-run2.json` | `bb99ee9e654e47a688dc527e5f6a4d0a453e53b24cc09eb6c44ff68c02d9d1c5` |
| `after-run1.log` | `6c1877f8b2b84bb9d24c9efd8c4602685d0a72a1c680ff10aeb938525fc42bd1` |
| `after-run1.json` | `b2b7532d6b6c335be525ddd3be9fb907ef7b7affe2c42ac428f4349affb2daa0` |
| `after-run2.log` | `6a92407a2c42c2bb1842edf6531dd5e23b77de509064df4d4e6920eb1e5ce4ea` |
| `after-run2.json` | `467bd358a8d141b344780dc7d89fe17821412ee3efac8cc7992b95558e958d3f` |
| `summary.json` | `745d6b4fd4751756cabe74337f6715c40dddc8f302ce0b0181041eb9b8ddc70d` |
| `build-before.log` | `422a2fbc3a14c5bda1bd82cc5a3f3626b96c4bb806835c26dc0e15e7c85d2e76` |
| `build-after.log` | `48366ff2deaf296a3e50e7da14ac6d1fe54a6fe396db44181bb4173ea4d62507` |
| `build-before-checksum-red.log` | `afceb8f9055d44a70e7da3248b46d4ff6f554df3fe6c61bcc48651911fc7d64b` |

## QEMU 9.2.1 and nested-lock addendum

Subsequent QEMU 9.2.1 work supersedes the earlier open-parity statements in
this packet.  The mount callback exposed a nested
`ext4_readlink -> ext4_fread` acquisition; a C no-lock helper split plus two
error-path unlock corrections now pass inline and block-backed symlinks on RV
and LA at eight harts.  The lwext4 build script also always rebuilds its C
archive when Cargo executes, preventing a stale generated `.a` from masking
the change.  Full identities and reference-version logs are in
`2026-07-18-qemu-9.2.1-kernel-gates.md`.

The host-wall A/B above used a four-byte QEMU FDT property and measured the
same 10 MHz conversion used by the current source.  After that measurement,
the parser was extended to accept both DTSpec-valid 32-bit and 64-bit raw
property encodings, reject every other width, reject zero, and guard the
nanosecond conversion bound.  Current timer source SHA-256 is
`978dc4df870493af442150ab868770a4b1c5babf2b467277f272d5a27048a4d8`.
The extension does not change the measured four-byte QEMU path.

SPDX-License-Identifier: CC-BY-SA-4.0
