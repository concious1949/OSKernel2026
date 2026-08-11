# Review packets — compact router

Do not scan this directory during normal startup. Read `AGENTS.md` and
`PLAN.md`, then open only the packet routed below or explicitly named by the
current task.

## Active work

| Subject | Evidence |
| --- | --- |
| C11 libcore rlib integrity + storage contract (active; final kernels OJ-rejected: `ef0eb930…`/`b979c64c…` = focused 12/12 baseline only; run #5 TIME-RED does not prove EXT4_GLOBAL) | `2026-08-10-c11-libcore-integrity/README.md` |
| C10 executor liveness (closed 2026-08-09; official-run history continues to be read from here) | `2026-08-07-c10-executor-liveness/README.md` |
| C9 kernel fault classification (closed 2026-08-07: structured fatal + fixup, zero faults; ax-io freeze reclassified to C10 liveness) | `2026-08-07-c9-kernel-fault/README.md` |
| Three-remote development-path audit and legacy archive plan | `2026-08-05-three-remote-path-audit/README.md` |
| Candidate 188 shared-file writeback correction | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/05-candidate-188-la-tracefree-run1/` |
| Candidate 192 LA FPU retry timeout | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/11-candidate-192-la-fpu-trap-timeout/` |
| Candidate 193 LA task/PC timing diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/12-candidate-192-la-taskpc-diagnostic/` |
| Candidate 194 LA scheduler/FPU diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/13-candidate-194-la-scheduler-fpu-diagnostic/` |
| Candidate 195 LA thread-token timeout | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/14-candidate-195-la-thread-token-timeout/` |
| Candidate 196 LA executor-fairness diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/15-candidate-196-la-executor-fairness/` |
| Candidate 197 LA page-table guard timeout | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/16-candidate-197-la-pte-guard-timeout/` |
| Candidate 198 LA force-unlock removal | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/17-candidate-198-la-force-unlock-removal/` |
| Candidate 199 LA PTE guard/token rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/18-candidate-199-la-pte-guard-independent-token/` |
| Candidate 200 LA clone-order rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/19-candidate-200-la-clone-abi-order-red/` |
| Candidate 201 LA PTE/hart diagnostic rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/20-candidate-201-la-pte-hart-diagnostic/` |
| Candidate 202 LA thread/hart diagnostic rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/21-candidate-202-la-thread-hart-diagnostic/` |
| Candidate 203 LA clone lifecycle diagnostic rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/22-candidate-203-la-clone-lifecycle-diagnostic/` |
| Candidate 204 LA clear-TID exit diagnostic rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/23-candidate-204-la-clear-tid-diagnostic/` |
| Candidate 205 trace-free LA TargetTuple red | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/24-candidate-205-la-tracefree-full/` |
| Candidate 206 ext4 block callback red | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/25-candidate-206-la-ext4-block-lock-red/` |
| Candidate 207 ext4 operation lock red | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/26-candidate-207-la-ext4-operation-lock-red/` |
| Candidate 208 writev overlap diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/27-candidate-208-la-writev-overlap-diagnostic/` |
| Candidate 209 shared regular-read diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/28-candidate-209-la-shared-read-diagnostic/` |
| Candidate 212 physical-I/O overlap diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/32-candidate-212-la-physical-io-diagnostic/` |
| Candidate 213 bcache ownership diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/33-candidate-213-la-bcache-ownership-diagnostic/` |
| Candidate 214 dirty-buffer writeback diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/34-candidate-214-la-flush-reacquire-diagnostic/` |
| Candidate 215 virtio-share contiguity diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/35-candidate-215-la-share-contiguity-diagnostic/` |
| Candidate 216 virtio-share translation-base diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/36-candidate-216-la-share-base-diagnostic/` |
| Candidate 217 share-to-unshare translation diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/37-candidate-217-la-share-unshare-diagnostic/` |
| Candidate 218 process-teardown diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/38-candidate-218-la-process-teardown-diagnostic/` |
| Candidate 219 live-sibling cleanup rejection | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/39-candidate-219-live-sibling-cleanup/` |
| Candidate 220 cleanup-token-owner diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/40-candidate-220-cleanup-token-owner-diagnostic/` |
| Candidate 221 CRC32C equivalence check | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/41-candidate-221-crc32c-equivalence/` |
| Candidate 222 LA async-read shared-offset diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/42-candidate-222-la-async-read-overlap/` |
| Candidate 223 LA direct-write payload diagnostic | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/43-candidate-223-la-direct-write-payload-diagnostic/` |
| Candidate 224 O_TRUNC contract repair runbook | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/44-candidate-224-o-trunc-contract/` |
| Candidate 225 target-absent EXT4 atomic rename | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/45-candidate-225-ext4-rename-contract/` |
| Candidate 226 Cargo-new fault localization | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/46-candidate-226-cargo-new-fault-localization/` |
| Candidate 227 source-identical LA1 replication | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/47-candidate-227-la1-replication/` |
| Candidate 228 rename-fallback trace | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/48-candidate-228-rename-fallback-trace/` |
| Candidate 229 ax-errno direct-I/O trace | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/49-candidate-229-ax-errno-io-trace/` |
| Candidate 230 ax-errno backend-relative I/O trace | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/50-candidate-230-ax-errno-backend-relative-io-trace/` |
| Candidate 231 ax-errno error-level I/O trace | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/51-candidate-231-ax-errno-error-level-io-trace/` |
| Candidate 232 ax-errno mmap syscall trace | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/52-candidate-232-ax-errno-mmap-trace/` |
| Candidate 233 LA SIGILL provenance and delivery (closed 2026-08-01: red reproduced with zero SIGILL; SIGILL non-causal) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/53-candidate-233-la-sigill-provenance/` |
| Candidate 234 ax_errno producer/consumer file-access provenance (closed 2026-08-01: red reproduced; rmeta ingress proven as mmap/page-in) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/54-candidate-234-ax-errno-file-provenance/` |
| Candidate 235 first-byte divergence on mmap page-in (closed: write input ≠ file read-back at pages 0–46, tail exact) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/55-candidate-235-pagein-first-byte-divergence/` |
| Candidate 236 block-buffer stability (closed inconclusive) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/56-candidate-236-block-buffer-stability/` |
| Candidate 237 sector/block linkage (closed inconclusive; record flood) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/57-candidate-237-sector-block-linkage/` |
| Candidate 238 write-input contiguity (closed: kvirtio multi-page DMA root cause proven) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/58-candidate-238-writein-contiguity/` |
| Candidate 239 kvirtio DMA bounce (accepted 2026-08-01: hardened, deterministic red + three greens) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/59-candidate-239-kvirtio-dma-bounce/` |
| Candidate 240 SIGILL default action (accepted 2026-08-01: 8/8 focused greens x2, blocked-fault red/green) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/60-candidate-240-sigill-default-action/` |
| Candidate 241/C241b liveness diagnostics (closed: frozen clock rejected; futex contention observed; evidence archived, PCs mapped 2026-08-01) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/61-candidate-241-time-freeze-detector/` |
| Candidate 242 FUTEX_WAIT lost-wake contract (accepted; see also Phase 3 integration packet 63) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/62-candidate-242-futex-lost-wake/` |
| Phase 3 integration (C239+C240+C242 combined, dual-arch focused verification, smoke) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/63-integration-phase3/` |
| Candidate 243 cargo-stage stall diagnostic (open: systematic post-ax-io stall; jobserver/token pipe leading hypothesis; intermittent code-page overwrite secondary) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/64-c243-cargo-stall/` |
| Candidate 244 blocking-wait4 chain (green 4/4: wait4 machinery exonerated) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/64-c243-cargo-stall/` |
| Candidate 248 exact-patch integration provenance (closed by file-hash/patch proof and clean rebuild; original ELF-prefix labels were not commits) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/64-c243-cargo-stall/c248-patch-provenance/` |
| Candidate 245 high-volume I/O + exec stress (green: virtio/futex/exec paths exonerated) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/65-c245-io-stress/` |
| Candidates 246/247 concurrency reproducers (focused shapes green; full-build corruption/hang not reproduced) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/66-c246c247-concurrency/` |
| Clean-export audit (substantive audit complete; byte-reproducible strict export; official ladder and public-main document pending) | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/67-clean-export-audit/` |
| Layer B LA kernel-window TLB refill root cause | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/68-layerb-tlb-refill/` |
| Layer B m2–m36 diagnostics and window handoffs | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/69-current-status-20260802/` |
| m37–m54 correctness closure and trace-free pre-acceptance candidate | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/70-tracefree-preaccept-20260804/` |
| Perf phase A1+A2: exec diagnostic removal, TLB_EPOCH_SEEN hardening, focused A/B | `buildstorm-current-20260726/187-official-natural-mmap-diagnostic/71-perf-phase-a1a2-20260805/` |
| C7 SA_SIGINFO / rt_sigframe ABI red→green + official RV 20-pt run + first-fault A/B (2026-08-06) | `2026-08-06-c7-siginfo-red/README.md` |
| C8 RV rust-ar first fault pc=0x68466: provenance, forensics, probes, three-group comparison (closed 2026-08-07; C9 continues from the build stall) | `2026-08-06-c8-rustar-first-fault/README.md` |

## Current official inputs

| Subject | Evidence |
| --- | --- |
| Source, replacement images, tg-xtask, exact hashes | `2026-07-30-official-resource-sync.md` |
| Public-share byte attestation | `2026-07-30-current-share-attested.txt` |
| 3,000-second platform limit | `2026-07-30-platform-time-limit.md` |

## Accepted baselines

| Subject | Evidence |
| --- | --- |
| Official CAgent 10/10 and mincore closure | `2026-07-22-mincore-fix.md` |
| Frozen P2 fork/COW baseline | `p2-baseline-freeze-20260726/` |
| CSLab execution conventions | `2026-07-23-cslab-execution-guide.md` |

## Historical archive

`2026-07-30-plan-history-archive.md` begins with the byte-identical former
7,270-line `PLAN.md` and appends later compacted handoffs. It preserves
candidate history and old checkpoints but is not a startup document. Search it
for a specific candidate number or fact instead of loading it wholesale.

New experiments should keep commands, hashes, complete logs, statuses, and
input provenance inside one candidate directory. `PLAN.md` receives only a
short result, the next action, and the evidence path.
