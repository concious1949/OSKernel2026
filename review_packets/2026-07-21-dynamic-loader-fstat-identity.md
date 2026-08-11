# Dynamic-loader file-identity diagnosis

Date: 2026-07-21 (Asia/Seoul)

## Current goal

Turn the bash/rustc multi-DSO failure into one deterministic red/green kernel
contract before changing the loader, VFS, or official images.

## Latest evidence

- RV QEMU transcript:
  `/home/yxzhang/oskernel-final-2026-build/qemu-output-rv.txt`, modified
  2026-07-21 15:23:59 CST, 5,051,163 bytes, SHA256
  `d134e21c253604e040bf449311c9f8273da0039a445d04f6760017fb701c94f8`.
- Latest unchanged official RV judge directory:
  `/home/yxzhang/oskernel-final-2026-official-assets/6852e65d/logs/official-rv-20260721T043816Z`.
  QEMU status is 0, all ten CAgent entries are `pass: 0`, and all four
  BuildStorm entries are `pass: 0`.  SHA256 values are
  `a237bb31...e1937` (serial), `9de3893a...b3f9fb` (CAgent JSON), and
  `22630184...e1480b` (BuildStorm JSON).
- Every displayed file-backed mapping reports `verify=ok`.  The probe compares
  only the first 32 bytes at each mapping start, so it is strong evidence
  against the observed wrong-file/stale-page theory, not a proof of all mapped
  bytes.
- bash maps `libtinfo.so.6`, then emits missing GLIBC-version errors; libc is
  not mapped.
- rustc maps `libgcc_s.so.1`, then emits the same class of errors; libc is not
  mapped.
- `/bin/sh`, whose first and only direct dependency is libc, maps libc and
  starts the BuildStorm group.
- Direct `ld-linux --list /usr/bin/bash` has the same missing-version errors
  and lists only libtinfo plus ld.so.  Its process nevertheless exits 0, so the
  printed `LD_LIST status=OK` marker is a false green.

## Highest-confidence hypothesis

The active EXT4 adapter assigns `stat.ino = 1` to every file and does not set a
filesystem device ID, leaving `stat.dev = 0`.  glibc ld.so uses the
`(st_dev, st_ino)` pair when deciding whether an opened object is already in
the link map.  The first mapped dependency can therefore alias the later libc
open, which explains both the missing libc mmap and why the error names the
first dependency.

The official RV image does not contain this alias.  Read-only debugfs reports
different inode numbers, including bash 12933, libc 16243, and libgcc_s 16276;
libtinfo's public path is a symlink with inode 16342 and resolves to its own
regular-file inode.

This is a causal hypothesis, not an accepted root cause, until a focused
identity probe goes red and the minimal identity correction makes the
unchanged behavior probes green.

## Ranked falsifiable hypotheses

1. **EXT4 `(dev, ino)` aliasing.**  Prediction: a static guest probe reports
   the same pair for the dereferenced libtinfo, libgcc_s, and libc files.  A
   real stable identity causes ld.so to mmap libc after the first dependency.
2. **User-visible stat ABI corruption.**  Prediction: kernel-internal identity
   values differ after the adapter correction but a raw guest `fstat` or
   `statx` probe reads wrong fields on one architecture.  Fixing structure
   layout/conversion makes the raw and libc probes agree.
3. **Loader mmap/file identity outside stat.**  Prediction: identity is
   pairwise distinct but ld.so still suppresses libc before calling mmap.
   Trace `openat -> fstat/statx -> mmap -> close` with fd, path, dev, ino, size,
   and return code to locate the decision boundary.
4. **AUXV or initial-stack layout.**  Lower priority because direct
   `ld-linux --list` and normal PT_INTERP entry show the same failure.  Revisit
   only if file identity is correct and libc still disappears; compare
   `AT_PHDR`, `AT_PHENT`, `AT_PHNUM`, `AT_ENTRY`, `AT_BASE`, stack alignment,
   and program/loader mapping ranges with Linux.

Forcing libc to load first or reordering `DT_NEEDED` is rejected: that is not a
Linux kernel responsibility and would hide the kernel contract violation.

## Required red/green loop

1. Use the known-working static `/glibc/busybox` on a disposable copy of the
   official image to stat the dereferenced architecture-specific libtinfo,
   libgcc_s, and libc targets.
2. Assert pairwise-distinct `(st_dev, st_ino)` tuples.  Capture an unchanged
   current-kernel red run and a read-only Linux/debugfs reference.
3. Tighten the ld-list assertion: require a libc list/map entry and reject any
   `version .* not found`, regardless of process exit status.
4. After the smallest identity fix, require identity, ld-list, bash, rustc, and
   libc-only `/bin/sh` to pass on RV and then LA under QEMU 9.2.1.
5. Only then run the unmodified official judges and cumulative regression.

## Gate status

- Focused mmap first-32-byte identity gate: green (`verify=ok`); full mapping
  correctness is not proven by this probe alone.
- Focused file-identity gate: not yet implemented; predicted red.
- bash runtime: red.
- rustc runtime: red.
- Latest official RV judge: CAgent 0/10, BuildStorm 0/4.
- Latest official LA judge after these specific fixes: not yet recorded.
