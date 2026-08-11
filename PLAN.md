# PLAN — OSKernel 2026 Final

Updated 2026-08-11 (C11 OJ-trial candidate FROZEN: production RV
`5528790d9de9…` / LA `e30044996f1c…` built feature-off (`make -B all`, 0
errors, 256 MiB heap, zero probe strings). Gates: storage-contract target
group dual-arch ALL-GREEN 1× each — RV's NEXT group triggered the KNOWN
executor panic, not a clean shutdown; RV short-core is PROGRESS-GREEN /
TIME-RED (qemu-status 124, NO completion marker; compile passed EVERY prior
corruption point, st_name 0). The prior final RV `ef0eb930…`/LA
`b979c64c…` was OJ REJECTED (libcore rlib `st_name` archive error recurs;
run #5 TIME-RED did NOT prove the ext4fs global lock fixed it — retracted,
C11 packet). macOS Git publication authorized 2026-08-11; OJ not submitted.
Read `AGENTS.md`, this file, and packet
`review_packets/2026-08-10-c11-libcore-integrity/README.md` only; other
history is routed by `review_packets/README.md` (C8/C9 superseded detail in
`2026-07-30-plan-history-archive.md`, appendix 2026-08-07).

## Gate dashboard

- Active candidate: uncommitted C9+C10 tree (no .git at the sync
  endpoints), FROZEN (C11). Default heap 256 MiB (build.rs `0x1000_0000`;
  .bss 264.8 MiB both arches). Probes removed: alloc-fail, panic-stack,
  LAST_SYSNO, heap heartbeat, nchunks, watchdog heap diag, temp allocator
  API, lwext4 malloc-fail probe (vendor checksum refreshed `460efd149f67`).
  stallprobe feature-off. 4 memory fixes kept (C10c buddy, IRQ-safe heap,
  segmented MemSet + spine + chunk fallback, MemArea 64 B, quarantine
  reservation, freeram fix, O_APPEND fix). Phase-2 gate CLOSED (2026-08-09):
  allocator 18/18 in pinned container; bare `make -B all` -> kernel-rv
  `ef0c364a…` / kernel-la `68f57964…` (real ELFs, log
  `.local/logs/build-freeze-20260809.log`); runner/validator suite ALL PASS;
  assets complete (`b5ec6ef8` clone + 11/11 hash verification).
- Run37 series (packet): run36zx..run37ze RED classes; run37zf FULL GREEN
  (`3bfb9b2f…`, image `cadb1946…`, serial `caa8a0b6…`); 64 MiB margin DROPPED.
- Trace-free scan: probe-tag scan of kernel/src + crates clean after the
  phase-1 removals (2026-08-09). No Layer B probe code.
- Focused contract regression: 12/12 GREEN on the OJ-REJECTED pair
  (`ef0eb930…`/`b979c64c…`, matrix logs/focused-matrix-final-eintr2-20260810;
  siginfo, futex, dma-bounce, signal-ppoll, wait4-chain, wait4-concurrent,
  both arches). BASELINE ONLY — OJ REJECTED (archive error recurs; C11
  packet); the earlier 11/12 matrix (b9786c0c/5b9c95cf) is NOT attributed
  to the candidate.
- Official BuildStorm: still 0/3 COMPILE. Official RV runs to date, all
  qemu-status 124 TIME-RED (3,000 s host gate; load samples in
  `.local/logs/rv-official{,-2,-3,-4,-5}{,-host-load}.log`): #1
  `ef0c364a…` TOOLCHAIN ok, minibuild crawled at load 29-44; #2
  `ef0c364a…` TOOLCHAIN+MINIBUILD ok, COMPILE killed at guest 2,444 s; #3
  `ef0c364a…` FIRST FUNCTIONAL FAILURE: libcore rlib archive corruption
  (`LLVM error: st_name (0xffffffff) is past the end of the string table of
  size 0x385b`); #4 `b1c79c37…` aborted (108-byte load log); #5 `b1c79c37…`
  (EXT4_GLOBAL) no archive error, passed run #3's point, but TIME-RED: NOT
  proof of fix; 12:53Z final `ef0eb930…` corruption recurs (`st_name
  (0xfffff000) … size 0x2320`), OJ REJECTED. Full run-by-run evidence +
  reclassification: C11 packet. EXT4_GLOBAL retained
  (kernel/filesystem/ext4fs/src/lib.rs:34) with the "fixed corruption"
  attribution removed; corruption point varies between runs (0x385b vs
  0x2320) = content-under-reader signature, root cause OPEN (C11
  diagnostic). A parked-thread wait fix (entry.rs) was REVERTED (buddy
  free-list panic on first run, lib.rs:101); parked leak = tracked todo.
  (The recurring cargo "out of range integral type conversion" warning =
  1970-clock artifact.) Official runs WAIT for load1 < 10; focused
  regression cases run meanwhile (420 s caps at any load).
- C8/C9/C10 all CLOSED (2026-08-07/09): zero-SIGSEGV exec fix, structured
  kernel-fault fixup, executor liveness (run37zf). RV SIGILL blocked-fault
  panic (`executor.rs` `current_task()` None unwrap; line 293 in the C11
  tree, was 288) PROVEN pre-existing; separate tracking todo.
- macOS Git publication authorized 2026-08-11; OJ not submitted.

## C11 next action (the only next task)

0. C11-2 infra DONE (packet): c11diag probes (feature-gated), repro image
   `c11-repro-rv.img`, diag kernels `kernel-rv-c11diag-{bcb5b36f51ad,
   420f5f398f9a,c25cdeb5564f}`, preflight-gated runner
   `harness/final-2026/run-c11-repro-rv.sh [2400|3000]`.
1. Diagnostic runs (full detail in the C11 packet): run 1 (diag1
   `c11-diag-2400-20260810T164706Z`) FUNCTIONAL RED at guest ~1,240 s —
   `st_name (0xffffffff)… size 0x2320`, SAME point as the 12:53Z final;
   DMA/device EXONERATED (0 gaps/mutations/mismatches; 8,490 discontinuous
   slices all bounced). Run 2 (diag2 `c11-diag-2400-20260810T174310Z`):
   archive writes STRICTLY SEQUENTIAL (offset/clamp exonerated); three
   IDENTICAL 43,277-byte chunks = write-content anomaly UNRESOLVED; 465
   READBACK-MISMATCH judged LIKELY sector-map collision artifacts; st_name
   did not fire. Run 3 (diag3 `c11-diag-2400-20260810T183412Z`) ABORTED per
   operator direction — no more attribution runs; goal switched to shipping
   an OJ candidate.
2. C11-3 CANDIDATE BUILT + FROZEN (2026-08-10): production feature-off
   kernels RV `5528790d9de9…` / LA `e30044996f1c…` (`make -B all` offline,
   0 errors, real ELFs, 256 MiB heap, zero probe strings — build
   `logs/build-c11-production-20260810.log`). Gates: storage-contract target
   group dual-arch ALL-GREEN 1× each — RV `storage-contract-rv-20260810T190112Z`
   qemu-status 0, but the NEXT group (buildstorm-multi-musl) immediately
   triggered the KNOWN executor panic (executor.rs:293), NOT a clean
   shutdown; LA `storage-contract-la-20260810T190640Z` qemu-status 0,
   splice-musl after completed code 0; one msync raw-flags validation fix +
   one test-order fix in between). RV production short-core
   (`c11-diag-2400-20260810T190735Z`) is PROGRESS-GREEN / TIME-RED:
   qemu-status 124, NO completion marker (group still running at guest
   2,177 s, host 2,400 s timeout), but the compile passed EVERY prior
   corruption point incl. the 12:53Z-final death line, st_name 0, no
   errors. Source frozen: manifest `kernel-source-manifest-c11.sha256`
   (177 files, tree hash `3c05b83d0016b7f7ba9c…`); handoff doc
   `official-assets/b5ec6ef8/macos-git-handoff-c11-20260810.md`. macOS Git
   publication authorized 2026-08-11; OJ not submitted. Next: OJ trial on
   Git-authority audit; on authorization, commit + manual OJ trial on
   GitLab main; official 3,000 s matrix later in quiet windows. The
   contract fixes in this candidate: lseek negative -> EINVAL; pwrite
   negative/overflow validation; lwext4 ftruncate extension + old-EOF-tail
   zeroing + fwrite beyond-EOF allocates at the target logical block + fseek
   relax/SEEK_END sign fix + Rust file_seek clamp removed (vendor checksums
   refreshed); BlkDriver::flush + VIRTIO_BLK_T_FLUSH + ext4 cache/device
   flush + sys_fsync/sys_sync real; FileAreaMeta file_end (MAP_SHARED last
   page bounded writeback, no page-boundary growth) + eager-fill zero tail;
   sys_msync range/flag validation + writeback + backend flush; C239
   dma_safe_slice per-page continuity. Storage-contract test program +
   scripts + dual-arch binaries (harness/final-2026/storage-contract-*). No
   parked-thread experiment, heap growth, perf tuning, or resident probes.
3. Remaining gates (later, quiet windows, on authorization): official
   3,000 s matrix (RV validator PASS, LA1/LA2 PASS, CAgent 10/10); any
   qemu-status 124 / missing marker / archive error = RED. OJ trial
   decides: st_name recurs -> functional RED (restore first-boundary
   diagnostics); COMPILE+CAgent ok -> OJ-GREEN; first failing group ->
   targeted fix.

## Execution boundary

- `mypc:/home/yxzhang/projects/oskernel-final-2026`,
  `sirgroup:/data/users/yxzhang/projects/oskernel-final-2026`,
  `cslab:/home/yxzhang/projects/oskernel-final-2026`, and macOS are one
  Mutagen Two Way Safe source tree; never edit two endpoints concurrently.
  Remote `.git` is excluded, so macOS is the Git authority.
- Trusted builds/QEMU run only from the sirgroup canonical path. Resources are
  under `2026OSImage-Pub/.local`; the pinned container has manifest
  `8d501be5…` + config `60e9bfa0…`. CSLab is read-only historical fallback.
- Use the pinned offline contest container, QEMU 9.2.1, 8GiB, 8 vCPUs,
  official images, `-snapshot`, and the exact 3,000-second official limit.
- Do not change official tests/images/markers/clocks/CPU count. No push, OJ,
  destructive source cleanup, or performance trade against correctness.

## Retained accepted baseline

C188 writeback offset; C192 LA FPU retry; C198 no cross-thread
force-unlock; C224 O_TRUNC/allocator/hlt/validator; C225 atomic
same-mount EXT4 rename; C239 contiguous virtio DMA bounce; C240 default
user SIGILL terminates; C242 32-bit FUTEX_WAIT recheck; C248 direct-map
`virt_to_phys` + exited-task completion; C5 sys_ppoll/poll sigmask; C6
`tlb_epoch_bump` local-hart flush (LA1 stale-TLB chain); C7 SA_SIGINFO a1
+ rt_sigframe + mask semantics.

## Layer B correctness closure

LA kernel-window refill; cross-hart stale-TLB epoch; COW local TLB flush;
frame quarantine; virtio read bounce; clone child-before-yield; sbrk Mmap
type; exec sibling-thread exit; ext4 dir open real inode; default SIGSEGV
immediate exit. Evidence: `...70-tracefree-preaccept-20260804/README.md`.

## Storage/synchronization state

One Mutagen source tree `oskernel-final-2026--{mypc,sirgroup,cslab}`; sirgroup
is the sole active Linux endpoint; never edit two endpoints concurrently.

## C8/C9 (CLOSED, 2026-08-07; packets)

C8 `reset_sigaction_table()` exec zero-SIGSEGV at -smp1/-smp8 (pcb sigaction
corruption on pcb heap reuse) — `2026-08-06-c8-rustar-first-fault/`. C9
user/kernel fault split on `TrapFrame::from_user()` + `fixup_kernel_fault()`
demand-page/COW retry; trapfix2 ZERO kernel faults, passed the C8 freeze
point; the ax-io freeze was RECLASSIFIED as C10 liveness — `2026-08-07-c9-kernel-fault/`.

## C10 executor liveness (C10a CLOSED; C10b CLOSED; C10c allocator CLOSED 2026-08-09)

- Packet: `review_packets/2026-08-07-c10-executor-liveness/` — full detail.
- C10a/10b: pcb Mutex during O(K) tracker scans (exec hang + ax-io freeze);
  BTreeMap split_off. C10c allocator: O(1) dealloc + used-bitmap pyramid +
  TrackerMap Empty|One|Many + segmented MemSet + MemArea 64 B + O_APPEND;
  unit tests 18/18; run37zf FULL GREEN at 256 MiB — CLOSED.
- Sirgroup migration (DONE): pinned container (8d501be5…/60e9bfa0…), QEMU
  9.2.1, official images under `2026OSImage-Pub/.local`; offline 256 MiB
  dual-arch rebuild byte-identical; CSLab watcher stopped.
- Phases (packet detail): phase-3 + 256 MiB closure CLOSED; probe removal
  DONE; synthetic x8/x4 matrix CANCELLED; focused 12/12 GREEN (pre-C11);
  official RV host-gated; LA1/LA2 + CAgent 10/10 + boards pending.
- Local fallback runner (packet `runs/run-fallback-test-monitor.sh`):
  SMP=1|8, disposable sparse image reuse (used by run35+); no change to
  official tests/markers/runner.

## Completion definition

Pre-board completion requires trace-free BuildStorm LA1+LA2+RV within the
official limit, CAgent RV+LA 10/10, preliminary compatibility, clean-export
reproducibility, and board runbooks. QEMU success is not physical acceptance.

Fixed official inputs: source `b5ec6ef8497e1818cbdec3b54bb722f036e57972`,
tree `48bf203392eff13d85e7ad51674be4e615c4c2f1`, assets
`2026OSImage-Pub/.local/official-assets/b5ec6ef8` on sirgroup, platform limit
3,000 seconds, historical baselines RV 1616.09s and LA 1985.21s.
