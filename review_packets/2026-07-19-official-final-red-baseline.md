# Official final-2026 red baseline

Date: 2026-07-19 (Asia/Seoul)

## Scope

This packet records the first unchanged official-image runs with the current
dual-architecture kernels.  It is a red baseline, not a pass claim.  The
official images, scripts, judges, result markers, and clocks were not modified.

Both runs used the source-verified QEMU 9.2.1 runner, 8 GiB RAM, eight vCPUs,
read-only verified images, `-snapshot`, the network-disabled pinned contest
container, full serial capture, and the official judges.

## Results

| Architecture | Kernel SHA256 | Image SHA256 | Serial SHA256 | QEMU | CAgent | BuildStorm |
|---|---|---|---|---:|---:|---:|
| RV64 | `711dcec6cfe7cbffa1bd40dce179f20a0c456721446d372ac28026f257d444fd` | `c03c6091eb1c400d4c1f400130d11810b00e18811d4e5c201e7f75802dfafde0` | `5e03aecc5f4d95306b1289b210d3df5bccc8029ed6ab374a7b1a560866dbd7ec` | 0 | 0/10 | 0/4 |
| LA64 | `ef85f554258b3cbc33be926c77d26bfe2cbfbcd9edbd3f698a6c4d8862ecd017` | `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550` | `14d6523da1887df686db16d432a5eecbbec28e89a5480c5dd538927a1600e3e6` | 0 | 0/10 | 0/4 |

Evidence directories:

```text
/home/yxzhang/oskernel-final-2026-official-assets/6852e65d/logs/official-rv-current-20260719T111212Z
/home/yxzhang/oskernel-final-2026-official-assets/6852e65d/logs/official-la-current-20260719T111708Z
```

QEMU status zero does not make either run pass.  Each directory contains
`run-metadata.txt`, `serial.log`, `serial.log.sha256`, `qemu-status.txt`,
`cagent-judge.json`, `buildstorm-judge.json`, and judge stderr.  The runner
returned failure after detecting a later guest kernel panic.

## Earliest shared failure

All required dynamically linked glibc programs fail before their own logic:

```text
RV: dynamic interpreter not found: /lib/ld-linux-riscv64-lp64d.so.1
LA: dynamic interpreter not found: /lib64/ld-linux-loongarch-lp64d.so.1
```

Consequences visible in the unchanged official scripts:

- `rustc`, `cargo`, `tee`, `nproc`, and `sync` cannot execute;
- toolchain, minibuild, and compile markers report failure;
- CAgent timing commands cannot execute, so all ten cases receive zero;
- no per-case CAgent time is accepted by the judge.

This shared loader/rootfs front door precedes socket behavior, BuildStorm
performance, and the individual CAgent workloads.  It is the first repair
target.

## Secondary failure

After the scored glibc groups, the current init process continues through
additional compatibility scripts present in the image.  Both architectures
later panic in `kernel/src/syscall/fd.rs:414` during `interrupts-musl`:

```text
panic: 'can't handle the file: Device now'
```

This panic is real and remains open, but it is downstream of the shared glibc
loader failure and does not explain the 0/10 or 0/4 judge results.

## Next gate

Create a deterministic focused guest test that executes one official dynamic
program and asserts the architecture-specific interpreter failure.  Enable the
existing opt-in loader trace only in a disposable diagnostic image, rank
falsifiable path-resolution hypotheses, and make the smallest shared fix before
rerunning the unchanged official RV and LA images.
