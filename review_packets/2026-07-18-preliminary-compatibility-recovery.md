# Review Packet: Official Preliminary Compatibility Recovery

Date: 2026-07-18 KST

## Scope

The public `final-2026` branch requires final kernels to retain preliminary
compatibility, but the announced final CAgent and BuildStorm assets are not yet
published.  This packet records recovery work against exact, immutable copies
of the official `pre-20250615` preliminary release images.  It is not evidence
that the unavailable final judges pass.

All trusted guest runs use the source-verified QEMU 9.2.1 runner, the official
contest container, an isolated remote source directory, and QEMU `-snapshot`.
The dirty historical worktree and the original decompressed images are not
modified.

## Official image provenance

Artifact root:
`/home/yxzhang/oskernel-final-2026-artifacts/preliminary-compat-qemu921.I6BByi`

- RISC-V compressed SHA256:
  `2b59aee4d26681b2d78a8faa615ac216f723a8ea157544e7867bbc8c77aac087`
- LoongArch compressed SHA256:
  `3cbeae1095d788cd8255e4929bcc6dace96dbe4999b6eaec003ae6fe2cdba42b`
- RISC-V decompressed SHA256:
  `95973543db6b84a9a5e70f30da466ce292867aff5b689fb14c88dc9406e378b8`
- LoongArch decompressed SHA256:
  `1aa79d03cf41e2a80ae4ed43771101c1e67ec8db41c3c20b77792fe6b1b85b50`

Both raw images are 4 GiB EXT4 files, mode `0444`, pass `e2fsck -fn`, and
contain the same 12 test scripts under both `/glibc` and `/musl`: basic,
busybox, cyclictest, iozone, iperf, libcbench, libctest, lmbench, ltp, lua,
netperf, and unixbench.

## Immutable-image RV baseline

The first full QEMU 9.2.1 run used the old score-oriented kernel profile.  It
was deliberately stopped after about 25 minutes once it had produced enough
deterministic red evidence; exit 143 therefore records an intentional stop,
not a guest acceptance result.

Log:
`preliminary-compat-qemu921.I6BByi/rv-full-qemu921.log`

Log SHA256:
`f4bdc1c08aadaeb31fb39219bff98e7cbee2e4542ca9a3d6e6023ae3fa4ce8fb`

The old profile skipped libctest-glibc, both cyclictest scripts, and both
unixbench scripts.  Its 60-second libcbench-glibc and 180-second
iozone-glibc budgets were shorter than the real workloads.  Network groups
reached daemon, dynamic-loader, and socket failures, and LTP produced many
non-zero cases.  Partial successes from the stopped run are diagnostic only.

## libcbench root cause and red/green

`File::open` previously interpreted Linux `O_TMPFILE` as an ordinary
`O_DIRECTORY` open.  glibc therefore received the `/tmp` directory fd instead
of an unnamed regular file.  libc-bench's stdio test then attempted five
million failed writes in each locked/unlocked variant.

Candidate 1, before the fix, completed libcbench-glibc only after 205 seconds;
the locked and unlocked stdio subtests took 91.3385 and 89.9488 seconds.
Candidate 2 returns `EOPNOTSUPP` for unsupported `O_TMPFILE`, allowing glibc's
normal create-and-unlink fallback.  The unchanged focused test then completed
in 28 seconds, and the same subtests took 1.8733 and 1.6227 seconds.
libcbench-musl completed in 31 seconds.  The same candidate completed all eight
official iozone invocations for glibc and musl in 281 and 332 seconds.

These measurements justify 90-second libcbench and 420-second iozone group
budgets without falsifying guest time.

## lmbench helper red case

The official image's `/tmp/hello` invokes the absolute path
`/code/lmbench_src/bin/build/lmbench_all`, while its active binary lives under
the current libc directory.  Candidate 2 attempted to populate the absolute
path with a VFS hard link.  The root is EXT4 and that adapter does not implement
cross-filesystem hard links, so the call failed silently.  The unchanged
focused QEMU run recorded 13 `lmbench_all: not found` errors and was
intentionally stopped.

Red log:
`preliminary-candidate-2/rv-lmbench-focused-qemu921.log`

Red log SHA256:
`b310a021e67f9ab8a2570666ad35edf2e4ea2105fb8b5ff31e072024444ce294`

Candidate 3 replaces the hard link with an EXT4 runtime symlink to the active
glibc or musl `lmbench_all`.  It does not change the official image or script.
The candidate builds both ELF kernels offline.  The unchanged focused run
completed glibc and musl in 201 and 135 seconds, both with code 0.  It recorded
two START markers, two END markers, zero helper-path errors, QEMU status 0, and
normal guest shutdown.

Green log:
`preliminary-candidate-3/rv-lmbench-focused-qemu921.log`

Green log SHA256:
`796de98044241948060d59816f4d9f691aa072e305c395750cfbaeebcd69d295`

## Candidate 3 build and narrow unit gate

Artifact root:
`/home/yxzhang/oskernel-final-2026-artifacts/preliminary-candidate-3`

The official container built with networking disabled:

- `kernel-rv`:
  `a70c722c8354e0bf6dfa24e8144ec22bf6dd8f77a9098e2fcbea88fc26cd6a04`
- `kernel-la`:
  `7592c02e19b6aac09d16cb34fbfd0ac562cee21619d0e1be05eb0570a16a1da5`

The restored `/dev/null` semantics test also passed offline (`1 passed; 0
failed`).  It checks EOF reads, full writes, character-device type, and Linux
device number 1:3.  The related `statx` conversion now uses Linux major/minor
encoding.  This is a narrow gate; the official network scripts still need
focused QEMU validation.

## Remaining acceptance work

- Focus-test official preliminary network and formerly skipped groups.
- Run cumulative no-skip RISC-V and LoongArch compatibility gates.
- Import and run the final CAgent/BuildStorm assets unchanged when published.
- Keep physical-board, licensing, process, and delivery gates separate from
  QEMU compatibility evidence.
