# BuildStorm Status Audit

Audited 2026-07-23 10:27 KST.  This packet is diagnostic evidence; BuildStorm
F3/G4 remains red.

## Verdict

- Overall planning estimate remains 66% complete (±5); no gate advanced.
- CAgent LKG remains accepted and preserved.
- LA has a valid official LKG red baseline: BuildStorm 0/4.
- RV does not yet have a valid official baseline; its only new run booted a
  rootfs with no `*_testcode.sh`.
- The current synchronized source is an unaccepted experimental candidate and
  must not replace the CAgent LKG.
- No QEMU, container, or BuildStorm process was running during the audit.

## Accepted LA LKG red baseline

Directory:
`~/oskernel-artifacts/buildstorm-la-lkg-20260723T012035Z/`

Serial SHA256:
`a08a53d013d661503f849bd650c68be317bb390eec5e80c58221aa1ffe56208d`

Official markers:

```text
BUILDSTORM_TOOLCHAIN fail
BUILDSTORM_MINIBUILD fail
BUILDSTORM_COMPILE mode=multi ok=false rc=127 elapsed_s=3.02 cores=8 bytes=0 arch=loongarch64
```

The official judge JSON contains four records, all `pass: 0`.  The immediate
toolchain error is stable:

```text
rustc: error while loading shared libraries: unexpected reloc type 0x00dd8170
```

The BuildStorm group itself finishes in 13 seconds with code 0 because the
official script reports its red markers and exits normally.  The same long
serial later reaches the unrelated `splice-musl` failure and is terminated by
the outer timeout; this does not turn the BuildStorm markers green.

## Invalid RV attempt

Directory:
`~/oskernel-artifacts/buildstorm-rv-20260723T010516Z/`

Serial SHA256:
`8bf773f974596b284bf6077ce1024872ce75376d4d5718bad287533b668f5cbd`

The guest reports:

```text
No *_testcode.sh found on root filesystem
```

It is runner/rootfs evidence only and cannot be counted as an official RV red
or green baseline.

## Overnight experiment inventory

Under `~/oskernel-artifacts/` there are 58 LA BuildStorm run directories:

- 43 contain `BUILDSTORM_TOOLCHAIN fail`;
- 43 contain the identical `unexpected reloc type 0x00dd8170` signature;
- zero contain `BUILDSTORM_TOOLCHAIN ok`;
- only the LKG baseline reaches a final `BUILDSTORM_COMPILE` marker;
- 51 serials end with QEMU signal-15 teardown, generally after the surrounding
  full suite reaches another timeout.

The latest run is
`buildstorm-la-readatfix-20260723T084203Z/`, serial SHA256
`6aa6f906125a42009c1a0524af8925d543b641c49cee6d97038fb1400ce97fac`.
It still produces the same relocation error.  It then emits
`BUILDSTORM_BEGIN`, starts `/usr/bin/cut` on `/proc/uptime`, never reaches the
compile marker, and is killed by timeout.  This is a regression relative to the
LKG baseline, not progress toward G4.

## Current source divergence

The synchronized source differs from the preserved CAgent LKG in at least the
following files:

| File | Current SHA256 | CAgent LKG SHA256 |
|---|---|---|
| `kernel/filesystem/ext4fs/src/lib.rs` | `db6f2fd3...ca5c55` | `a834e55b...05661` |
| `kernel/kernel/src/syscall/mm.rs` | `ccb4adc0...1418b30e` | `5466a346...51b1e12` |
| `kernel/kernel/src/tasks/task.rs` | `e662f45c...527bc2` | `c9234a57...72f85` |
| `kernel/kernel/src/user/mod.rs` | `4bd5dce8...66f18b` | `bca4e96d...d501d6` |
| `vendor/lwext4_rust-0.2.0/src/file.rs` | `51792a85...4a138` | `80b1b760...10d63` |

The candidate includes ELF-aware/whole-file behavior in generic `sys_mmap` and
EXT4 `readat`, a global mmap hint counter, page-fault/TLB experiments, and extra
diagnostics.  These changes are not individually hash-linked to the 58 runs,
did not remove the stable error, and now prevent the official group from
finishing.  Preserve the diff, but continue from a new isolated LKG worktree.

## Sparse-file evidence

The official LA image contains `/root/.cargo/bin/rustup` with:

- size: 16,547,096 bytes;
- SHA256:
  `09c3b7b029daeb4a51a2a39fc2330344baa11da71763b66ea72c0cae12a44240`;
- sparse extents:
  `(0-327)`, `(329-3293)`, `(3295-4039)`;
- logical holes: blocks 328 and 3294.

Its first LOAD segment covers file offset `0x0` through `0xcddc44`; the second
LOAD segment begins at file offset `0xcdf060`, virtual address `0xce3060`.
The dynamic section is at file offset `0xdcfe00`, virtual address `0xdd3e00`.
The relocation table starts at file offset/virtual address `0x3708`, contains
55,627 entries, and its first `r_info` value is `3`, not `0x00dd8170`.

The official RV `rustup` is 16,283,704 bytes and has logically continuous
extents `(0-2047)` and `(2048-3975)`; it does not exercise a sparse hole.

## Code-level root-cause hypothesis

`ext4_fread_no_lock` handles a sparse block in its initial unaligned branch,
but the aligned multi-block loop feeds `fblock == 0` into the contiguous-run
coalescer.  It can then read the first real block after the hole into the
hole's buffer position and advance logical accounting incorrectly.  The final
partial-block path also unconditionally reads `fblock * block_size`; when
`fblock == 0` it reads physical block zero instead of returning zeros.

This hypothesis explains all current observations:

1. smaller non-sparse dynamic binaries and official CAgent pass;
2. the large sparse LA `rustup` reaches ld.so with relocation data shifted or
   corrupted;
3. reading the whole file in one Rust `readat` call does not help because it
   still enters the same C loop;
4. changing mmap placement, TLB flushes, gap copying, or ASLR does not change
   the stable error;
5. RV may behave differently because its `rustup` has no logical hole.

The hypothesis is high-confidence but is not yet an accepted fix.  It must be
made red/green with a small sparse-read contract before implementation is
promoted.

## Next gate

1. Archive the experimental diff and start from an isolated CAgent LKG source.
2. Capture a valid official RV LKG baseline with the correct image/script.
3. Add a static sparse-file read contract covering middle and tail holes.
4. Fix only generic `ext4_fread_no_lock` hole handling.
5. Pass the sparse contract on LA/RV, then climb
   `rustc → cargo → minibuild → cut/uptime → tg-xtask`.
6. Run the unmodified official BuildStorm group on both architectures.
7. Only after G4, replay CAgent and cumulative regression, then profile.

No commit, push, OJ submission, official-test modification, or result-marker
weakening was performed during this audit.
