# Remote Execution

This is the active final-round remote execution contract.  It replaces the
retired WSL/Hermes workflow; do not use historical paths or sessions for this
candidate.

## Endpoint roles

| Endpoint | Canonical project path | Mutagen session | Role |
| --- | --- | --- | --- |
| macOS | `/Users/yuxuanzhang/Desktop/内核实现赛决赛` | `oskernel-final-2026--mac-backup` beta | Read-only source backup and OJ interface |
| mypc | `/home/yxzhang/projects/oskernel-final-2026` | Retired Mutagen beta | Read-only archive |
| sirgroup | `/data/users/yxzhang/projects/oskernel-final-2026` | `oskernel-final-2026--mac-backup` alpha | Sole source-edit, Git, build, and QEMU endpoint |
| cslab | `/home/yxzhang/projects/oskernel-final-2026` | Retired Mutagen beta | Read-only historical archive |

The old `oskernel-final-2026--{mypc,sirgroup,cslab}` Two Way Safe sessions are
retired and must not be resumed.  Terminating a session removes only Mutagen's
session state; do not delete or clean either endpoint.  The replacement
`oskernel-final-2026--mac-backup` session is One Way Safe with sirgroup as alpha
and macOS as beta.  It backs up source only and can never transport Mac edits
to sirgroup.  mypc and cslab remain read-only archives.

The sirgroup worktree uses external Git metadata at
`/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git`.  The local
branch `dev/post-c11-20260811` starts exactly at submitted OJ commit
`c3c8c4da758d05fde9700f8e7bd1db7f97651372`.  Use `dev/*` branches for frequent
checkpoint pushes and keep `main` at judged candidates.  The separate clone
`/data/users/yxzhang/oskernel2025-x` is bootstrap/fallback only, not a build or
development path.

All source edits now happen directly on sirgroup.  Inspect `git status` before
staging, commit coherent checkpoints to `dev/*`, and push those branches for
backup and review.  Promote only evaluated candidates to `main`.

The sirgroup index locally marks tracked historical `.codex-logs`, absent
editor settings, and the two build-generated `liblwext4-*.a` files as
`skip-worktree`.  Audit these exceptions with `git ls-files -v | rg '^S '`.  If
a remote change intentionally touches one, clear its bit with
`git update-index --no-skip-worktree -- <path>` before integrating it.

## Endpoint commands

Use the canonical directory explicitly:

```sh
ssh mypc 'cd /home/yxzhang/projects/oskernel-final-2026 && bash harness/final-2026/test-run-official-final-paths.sh'
ssh sirgroup 'cd /data/users/yxzhang/projects/oskernel-final-2026 && bash harness/final-2026/test-run-official-final-paths.sh'
ssh cslab 'cd /home/yxzhang/projects/oskernel-final-2026 && bash harness/final-2026/test-run-official-final-paths.sh'
```

Only sirgroup is a trusted build/run endpoint.  Build there with the pinned,
offline contest image `zhouzhouyi/os-contest:20260510`, QEMU 9.2.1, official
assets, `-snapshot`, 8 vCPUs, 8 GiB, and the platform's 3,000-second outer
limit.  Do not build or run architecture images on macOS, mypc, or CSLab.

For non-interactive host-side Cargo commands on `mypc`, source
`/home/yxzhang/.cargo/env` first.  The sirgroup toolchain is the pinned
container, not its host PATH.  Do not pull images during an offline
verification run.

## Sirgroup resource root

All generated and large resources live beneath the source-excluded directory
`/data/users/yxzhang/projects/oskernel-final-2026/2026OSImage-Pub/.local`:

- `container/`: the verified offline contest-image archive;
- `qemu-9.2.1/`: RV/LA binaries, shared data, and build logs;
- `official-assets/b5ec6ef8/`: pinned archives, manifests, and raw images;
- `builds/`, `images/`, `monitors/`, and `logs/`: candidate and run artifacts.

The image has Docker v2 manifest digest `8d501be54f4d...` and config digest
`60e9bfa0ecdc...`.  CSLab's classic image store exposed the config digest as
`.Id`; sirgroup's Docker 29 containerd store exposes the manifest digest.
Treat the pair as the fixed image identity.  The project-local archive is the
offline recovery source; Docker-managed unpacked layers remain under
`/data/docker-engine`.

## Compatibility and legacy paths

`mypc:/home/yxzhang/oskernel-final-2026` is a compatibility symlink to the
canonical mypc path.  It may remain for old shell history, but all current
documentation and automation must use the canonical path.

On CSLab, preserve the synchronized final-round source and all historical
evidence as read-only fallback data.  `/home/yxzhang/oskernel-final-2026-codex`
is a separate historical Git repository with local modifications; it is
neither a sync target nor a deletion candidate.
