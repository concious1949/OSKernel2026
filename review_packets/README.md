# Review Packets - Compact Router

Do not scan this directory during normal startup. Read `AGENTS.md` and
`PLAN.md`, then open only the packet named by the current task.

## Active Packet

| Subject | Evidence |
| --- | --- |
| C16 RC1 main release (fs writable-directory EISDIR + empty-path ENOENT; pre-fix RED → post-fix GREEN dual-arch; clean-export hashes RV `ff1ffc90…` / LA `9b83d8fb…`; LA official-shape GREEN ×2, RV 3,000 s TIME-RED) | `2026-08-17-c16-rc1/README.md` |
| C15 BuildStorm score campaign, candidate `e572f6c` (official 436.2 at `503cd7b`: CAgent 20/20, LA storm at 872 s, RV killed mid-ax-posix-api; freeze + OJ log copies + campaign runs) | `2026-08-16-buildstorm-e572f6c/README.md` |
| C14b sort_rebuild swap_remove scramble (deterministic model replay; fix in `e572f6c`; RED/GREEN dual-arch + ladder GREEN; CLOSED) | `2026-08-15-la-ojshape-sortrebuild-scramble/README.md` |
| C14 libcore archive first-boundary diagnosis (inode-identity c11diag; R1/R2 TIME-RED, R3 LOAD-CONTENDED reached archive boundary + first 8 KiB read-back CLEAN but cap cut the rest — attribution-insufficient, route CLOSED 2026-08-14) | `2026-08-13-c14-archive-boundary/README.md` |
| LA rustc fixed-PC SIGSEGV capture (2026-08-14: decisive [first-fault] record — arena chunk released via mmap(PROT_NONE,MAP_FIXED) then written → vma-permission-denied; kernel fault-point behavior == Linux; divergence is earlier mmap/munmap/MAP_FIXED semantics) | `2026-08-14-la-sigsegv-capture/README.md` |
| MemSet sub_area MAP_FIXED-overlap stale-VMA fix (C14 pivot: root cause verified end-to-end, deterministic repro RED→GREEN dual-arch, cumulative gates 11/12 + storage-contract ALL-GREEN, final build byte-identical, LA OJ-shape closing run RED-diagnostic — C11 storm eliminated, new legit-denial handler-loop storm recorded) | `2026-08-14-mmap-fixed-overlap/README.md` |
| C13 post-CAgent state corruption (zero-fill/storage dual-arch RED + RV allocator/executor/DMA RED after cagent; baseline freeze + shortest-repro plan) | `2026-08-12-c13-post-cagent-corruption/README.md` |
| C12 CAgent-first scoring order (C11 ACCEPTED/40 classification + single initproc ordering change + OJ-shape diagnostic runner) | `2026-08-12-c12-cagent-first/README.md` |
| C11 libcore archive integrity, storage contracts, frozen production candidate, and submitted OJ trial | `2026-08-10-c11-libcore-integrity/README.md` |

C11 GitLab/OJ trial commit `c3c8c4da` is ACCEPTED (40 pts, user-reported
2026-08-12); classification and CAgent NOT REACHED evidence in the C12 packet.

## Immediate Predecessors

| Subject | Evidence |
| --- | --- |
| C10 executor liveness and allocator closure | `2026-08-07-c10-executor-liveness/README.md` |
| C9 kernel-fault classification and fixup | `2026-08-07-c9-kernel-fault/README.md` |
| C8 rust-ar first-fault investigation | `2026-08-06-c8-rustar-first-fault/README.md` |
| C7 SA_SIGINFO / rt_sigframe ABI closure | `2026-08-06-c7-siginfo-red/README.md` |

These packets are closed evidence. Open one only when a C11/OJ result points
back to its failure class.

## Current Official Inputs

| Subject | Evidence |
| --- | --- |
| Official suite source, replacement images, tg-xtask, and hashes | `2026-07-30-official-resource-sync.md` |
| Public-share byte attestation | `2026-07-30-current-share-attested.txt` |
| Exact 3,000-second platform limit | `2026-07-30-platform-time-limit.md` |
| Third-party source and license audit | `2026-07-18-third-party-license-audit.md` |

The official suite source is pinned at
`b5ec6ef8497e1818cbdec3b54bb722f036e57972`, tree
`48bf203392eff13d85e7ad51674be4e615c4c2f1`.

## Environment and Authority

- Active topology and Git authority: `../REMOTE_EXECUTION.md`
- Repository rules: `../AGENTS.md`
- Live gate dashboard: `../PLAN.md`
- Three-remote migration history: `2026-08-05-three-remote-path-audit/README.md`

The old Two Way Safe sessions are retired. The active
`oskernel-final-2026--mac-backup` session is One Way Safe from sirgroup to Mac.
This operational change is current policy, not a rewrite of old packets.

## Historical Archive

`2026-07-30-plan-history-archive.md` preserves the former long `PLAN.md` and
later compacted handoffs. Search it for a specific candidate, run, syscall, or
error string; never load it wholesale during startup.

The large `buildstorm-current-20260726`, preliminary freeze, sparse-read, and
worktree-cleanup corpora are local historical evidence and are intentionally
excluded from the published candidate. Older router links into those corpora
were removed here so the published documentation does not advertise dangling
paths.

## Packet Writing Rules

Each new failure class gets one directory containing:

- exact source/kernel/image/container/QEMU identities;
- commands and time limits;
- unedited result markers and exit statuses;
- red/green comparison and first failing boundary;
- verdict, limitations, and next action.

Keep raw logs, images, kernels, dumps, and repeated `runs/` data outside Git.
Commit the concise packet summary and small deterministic evidence only.
`PLAN.md` receives one short verdict and this packet path.
