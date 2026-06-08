# Project Goal

Build an OS kernel contest workspace that can be safely handed between Claude,
Hermes/DeepSeek, and Codex without losing state, wasting model quota, or
violating contest rules.

The final technical goal is to produce an OS kernel submission for the 2026
OS kernel implementation track that:

- Builds through `make all`.
- Produces the required `kernel-rv` and, later, `kernel-la` ELF outputs.
- Runs in the official contest Docker/QEMU environment.
- Mounts the contest EXT4 test image, discovers test scripts, emits the required
  `#### OS COMP TEST GROUP START/END <name> ####` markers, and exits cleanly.
- Passes an expanding local regression harness before each accepted task is
  committed.
- Maintains an honest development history with AI usage disclosure, baseline
  attribution, and meaningful commit messages.

## Current Strategy

Claude is responsible for macro strategy, baseline selection, high-risk
architecture choices, and phase reviews.

Hermes/DeepSeek is responsible for task dispatch, mechanical validation through
the harness, state updates, logs, context compression, and batching updates for
Claude.

Codex is responsible for executing one task at a time: editing files, running
the required checks, reporting results, and escalating when the task crosses a
rule boundary.

## Open Strategic Decisions

These are intentionally not decided in this scaffold:

- Baseline: from scratch or fork a known runnable kernel.
- Language: C/C++ or Rust.
- Initial architecture scope: assumed RISC-V first unless Claude decides
  otherwise.

