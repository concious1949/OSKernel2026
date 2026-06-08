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

## Draft Docker Command

This command is a starting point and should be verified on remote:

```sh
docker run --rm -it \
  -v "$PWD:/workspace" \
  -w /workspace \
  zhouzhouyi/os-contest:20260510 \
  bash
```

