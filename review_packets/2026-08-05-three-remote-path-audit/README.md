# 2026-08-05 three-remote path audit

Scope: retain the macOS project at
`/Users/yuxuanzhang/Desktop/内核实现赛决赛` and move all active remote execution
references to the canonical synchronized paths:

| Endpoint | Canonical path | Session |
| --- | --- | --- |
| mypc | `/home/yxzhang/projects/oskernel-final-2026` | `oskernel-final-2026--mypc` |
| sirgroup | `/data/users/yxzhang/projects/oskernel-final-2026` | `oskernel-final-2026--sirgroup` |
| cslab | `/home/yxzhang/projects/oskernel-final-2026` | `oskernel-final-2026--cslab` |

## Initial remote audit

All three canonical paths contained the synchronized source tree and passed
`harness/final-2026/test-run-official-final-paths.sh`.  `mypc` had host Git and
Cargo; `sirgroup` had Git/make but no host Cargo and unavailable Docker daemon;
`cslab` had Docker 27.4.1 and the exact pinned contest image
`sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac`.
The cslab container exposed Rust nightly 1.86.0, Cargo 1.86.0, and both pinned
RISC-V and LoongArch cross compilers.  mypc's Docker image was not cached;
no image was pulled.

The sessions exclude `.git`, so the cslab and sirgroup directories are
source-only mirrors rather than Git worktrees.  This is intentional: macOS is
the Git authority, cslab is the build/QEMU endpoint, and mypc/sirgroup are
lightweight diagnostic endpoints.

## Post-change validation and synchronization

The macOS path contract, official-runner path-escape contract, and Bash syntax
checks passed.  After flushing all three named sessions, each endpoint passed
both `test-remote-path-contract.sh` and `test-run-official-final-paths.sh` from
its canonical directory.  cslab additionally ran `make -n all` in the exact
pinned contest image with the canonical tree mounted read-only; it passed.

The final Mutagen snapshot reported the same state on alpha and every beta:
1,242 directories, 7,389 files, approximately 338 MB, zero symbolic links,
and `Watching for changes`.  No session reported conflicts.  This is a
lightweight path/toolchain verification only, not an official build, QEMU, or
architecture-acceptance result.

## Legacy-path inventory

* `mypc:/home/yxzhang/oskernel-final-2026` is a clean symlink to the canonical
  mypc source path.  Keep it as a compatibility entry until old shell history
  is retired; it contains no independent state.
* `cslab:/home/yxzhang/oskernel-final-2026` is a non-Git 12 KiB directory with
  zero files (39 empty directories).  It is not an execution path and may be
  removed only after a fresh `find`/`du` confirmation by the operator.
* `cslab:/home/yxzhang/oskernel-final-2026-codex` is an independent repository
  at `b891436`, with no object for current commit `ecb6d169`.  It has 144
  modified tracked files (+3,286/-825 unstaged), 108 porcelain untracked
  entries (225 untracked files), and 69 content differences plus 121 one-sided
  paths versus the cslab canonical source tree.  It must not be deleted.

## Required archive plan for the cslab `-codex` tree

1. Stop all writers to that old tree; do not use `git clean`, reset, worktree
   prune, or any deletion command.
2. On cslab, record `git status --porcelain=v1`, `git diff --binary`,
   `git diff --cached --binary`, `git ls-files --others --exclude-standard`,
   `git bundle create`, and SHA256 hashes into a timestamped directory outside
   both synchronized project roots.
3. Make a read-only compressed archive that includes its `.git` directory and
   untracked files; hash it, then independently list and verify the archive.
4. Restore the archive into a fresh disposable directory and compare its HEAD,
   status counts, and patch hashes with the manifest before any cleanup.
5. Only after explicit authorization and successful restoration may the old
   directory be removed.  Keep the manifest and archive in durable cslab
   storage, not in Mutagen.
