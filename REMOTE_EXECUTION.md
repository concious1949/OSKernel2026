# Remote Execution

Primary execution target:

```text
ssh -p 2222 lenovo@100.92.143.96
```

The user's intended setup is:

- Mac workspace is synced to the remote WSL/server through Mutagen.
- The Codex executor that builds and tests kernel code should run on the remote.
- Official contest Docker image should be used remotely:

```text
zhouzhouyi/os-contest:20260510
```

## Why Remote Is Ground Truth

The local Mac is Darwin/arm64 and should not be treated as the contest build
truth. The contest environment pins Docker/QEMU/toolchain versions, including
QEMU 9.2.1 and cross toolchains for RISC-V and LoongArch.

## Required Verification

Before kernel implementation tasks begin, record:

- Remote workspace path.
- `uname -a` on remote.
- Docker availability.
- Whether `zhouzhouyi/os-contest:20260510` is present or can be pulled.
- Exact docker command used for the harness.

## Verification: 2026-06-08

Command target:

```text
ssh -p 2222 lenovo@100.92.143.96
```

Observed remote state:

- Hostname: `LAPTOP-AM2436B4`
- Remote home: `/home/lenovo`
- Kernel: WSL2 Linux `6.6.87.2-microsoft-standard-WSL2`
- Architecture: `x86_64`
- `git`: `/usr/bin/git`
- `make`: `/usr/bin/make`
- `docker`: not found in remote PATH
- `podman`: not found in remote PATH
- `mutagen`: not found in remote PATH
- `qemu-system-riscv64`: not found in remote PATH
- Official image `zhouzhouyi/os-contest:20260510`: not present remotely

Observed local Mac state:

- `mutagen`: `/opt/homebrew/bin/mutagen`
- Existing Mutagen sessions sync `/Users/yuxuanzhang/Desktop/2025-2026-2/fixture`
  to `/home/lenovo/fixture`; this kernel workspace is not currently synced by
  those sessions.
- Local Docker exists at `/usr/local/bin/docker`, but local Mac/Darwin should
  not be treated as the contest ground truth.

Conclusion:

Remote WSL is reachable and is the right architecture, but it currently lacks
Docker/QEMU in PATH. Before kernel implementation starts, either install/enable
Docker on WSL or use another remote execution path that can run the official
contest image. A dedicated Mutagen sync session or GitLab clone/pull workflow is
also needed for this project directory.

## Draft Docker Command

This command is a starting point and should be verified on remote:

```sh
docker run --rm -it \
  -v "$PWD:/workspace" \
  -w /workspace \
  zhouzhouyi/os-contest:20260510 \
  bash
```
