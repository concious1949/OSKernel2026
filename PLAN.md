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
C11 packet). GitLab main/OJ trial is `c3c8c4da`; submitted 2026-08-11,
result pending; do not automatically resubmit).
Current task: post-C11 local investigation (RV executor slot panic) — packet
`review_packets/2026-08-11-post-c11-executor-slot/` (baseline + diagnostic
plan + decision table + evidence log). C11 (`c3c8c4da`) stays FROZEN/pending:
OJ result pending, no automatic resubmit. Read `AGENTS.md`, this file, and
the C11 packet + the post-C11 packet READMEs only; other history is routed
by `review_packets/README.md` (C8/C9 superseded detail in
`2026-07-30-plan-history-archive.md`, appendix 2026-08-07).

Post-C11 running status: the empty-slot panic did NOT fire in any run
(frozen x1, diag x3, fix1 feature-off x8 on both arches — zero panics, zero
EXEC-SLOT-MISS; boundary reproduced each time: ALL-GREEN -> next group
starts and runs). First valid diagnostic (deterministic):
`IllegalInstruction(0xffffffff) from_user=true slot=Task(4) sepc=0x20000b46`
— riscv64.rs:60 dispatched scause=2 with STVAL (instruction bits) as addr;
faulting PC is SEPC; kernel printed `[SIGILL] @ 0xffffffff paddr: None`.
Decision-table row from_user=true + Task(id) applied: FIX 1 (single change)
= `IllegalInstruction(stval)` -> `IllegalInstruction(context.sepc)` (LA
already uses era — parity; no signal ABI change). SIGILL arg now correct:
`[SIGILL] @ 0x20000b46 paddr: Some(0x929e9b46 …)`. Sigill testcode +
injector + runner built for BOTH arches (harness/final-2026/sigill-test-{rv,la},
images sigill-{rv,la}.img); feature-off fix1 kernels RV `22b4e9a1…` / LA
`325bea0d…` (make -B all, 256 MiB heap, zero EXEC-SLOT markers). Verification
3/5/6 GREEN: RV sigill 8/8 + storage-contract 2/2 (TOOLCHAIN ok); LA sigill
8/8 + storage-contract ALL-GREEN + cagent-glibc 10/10 PASS + qemu-status 0
clean shutdowns. NEW FINDING (pre-existing, NOT fix1): LA
copyfilerange-musl/splice-musl FAIL — byte-identical on frozen C11
`e3004499…` (`storage-contract-la-20260810T190640Z`) and fix1 `325bea0d…`;
splice ENOSYS + copy_file_range content mismatch = LA syscall gaps, tracked
for the official LA1/LA2 gates; RV never reached those groups (unknown;
short-core is the vehicle). Diag infra (kept for the short-core):
TaskSlotSnapshot + current_task_slot_snapshot (no alloc/blocking,
current_task() unchanged) + feature execslotdiag (16-line rate limit,
[EXEC-SLOT-TRAP]/[EXEC-SLOT-MISS], never diagnostic_snapshot). Kernels:
diag `531cdb3c…`, fix1 `2f223f00…`. Verification: step 4 GREEN —
focused matrix 12/12 dual-arch on the fix1 feature-off pair
(`focused-matrix-fix1-off-20260811T1800Z`, all markers failures=0, zero
panics); steps 6/7 done (feature-off ELFs + wiki-check 37/37 + diff --check
+ harness self-tests). Step 8: attempt 1 (`…191629Z`) STALL before
TOOLCHAIN ok (cargo --version flake, same kernel exec'd cargo ok 4× today —
not a fix1/executor class); attempt 2 (`postc11-shortcore-2400-…200145Z`)
TOOLCHAIN ok + deep into the timed build, qemu-status 124 TIME-RED, ZERO
panics/EXEC-SLOT-MISS: the OLD BOUNDARY crossed with zero same-class panics
= **executor-slot issue CLOSED** (fix1 removed the C7-proven SIGILL-misroute
panic source; decision-table rows stay armed). Attempt 2 ALSO re-exposed the
C11 libcore corruption (LLVM sh_entsize error 0xFFFF_FFFF_FFFF_F000 at core
compile — same garbage-content family as C11 #3/#5): root cause OPEN per the
C11 packet, OUT of post-C11 scope; short-core stays TIME-RED as recorded.

## Gate dashboard

- Active candidate: C11 OJ trial `c3c8c4da` (kernel tree `767ad4ce`),
  submitted and FROZEN. Default heap 256 MiB (build.rs `0x1000_0000`;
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
  tree, was 288) PROVEN pre-existing — now the active post-C11 task.
- OJ trial submitted once at `c3c8c4da`; result pending, no automatic retry.

## Next task: post-C11 local investigation (executor slot panic)

C11 is FROZEN/pending — OJ result pending, no automatic resubmit; C11 history
(diag runs 1-3, frozen candidate, gates) is fully in the C11 packet. The only
current task is the pre-existing RV executor panic: `current_task()` unwrap
None on an empty executor slot (`kernel/src/executor.rs:293`), triggered
immediately after STORAGE-CONTRACT-ALL-GREEN when buildstorm-multi-musl
starts (RV `storage-contract-rv-20260810T190112Z`; the LA window was clean).
This is a local investigation, NOT a new OJ candidate. Packet: baseline,
diagnostic plan, decision table, evidence log at
`review_packets/2026-08-11-post-c11-executor-slot/`.

Order: (1) RED once with the frozen C11 RV kernel via the storage-contract
path, 300 s cap, one retry max; (2) diagnostic-only `TaskSlotSnapshot` +
`current_task_slot_snapshot()` (no alloc/blocking; current_task() semantics
unchanged) + kernel feature `execslotdiag` (16-line rate limit,
`[EXEC-SLOT-TRAP]` before synchronous-trap current_task(),
`[EXEC-SLOT-MISS]` on abnormal slot; fields hart/raw cause/TrapType/
from_user/SEPC/SP/trap args/slot snapshot; never the Vec-allocating
diagnostic_snapshot()); (3) ONE behavior change per the packet decision
table: from_user=false -> drop the addr>VIRT_ADDR_START source judgment,
IllegalInstruction arg unified to SEPC, raw cause 0/1 classified separately
from cause 2; from_user=true+Empty/Busy -> slot/PT/release_execution
ordering via rate-limited records in run_ready_task + add_user_task_with_cwd;
from_user=true+Task(id) -> RV trap-arg/dispatch, signal ABI untouched;
Uninitialized/OutOfRange -> executor init/CPU/hart mapping, no slot-array
widening. Retract unsupported hypotheses; never stack a second fix.

Verification (any RED stops and returns to this packet): execslotdiag RV
reproduce (no miss/panic, next BuildStorm stage) -> feature-off RV 2/2
(BUILDSTORM_TOOLCHAIN ok) -> sigill-test.c RV binary + injection + runner,
RV/LA 8/8, SIGTST status=OK failures=0 -> siginfo/signal-ppoll/wait4 focused
then full dual-arch 12/12 -> storage-contract 1/1 dual-arch -> feature-off
`make -B all` (real ELFs, 256 MiB heap, no EXEC-SLOT marker) -> wiki-check,
`git diff --check`, harness self-test -> one 2,400 s RV short-core (load1<10,
no parallel QEMU; TIME-RED recorded as such; executor issue closed if past
the old boundary with zero same-class panics). Official gates stay open:
3,000 s matrix, LA1/LA2, CAgent 10/10. OJ result decides the C11 path:
st_name recurs -> functional RED; COMPILE+CAgent ok -> OJ-GREEN.

## Execution boundary

- Sirgroup is the sole source-edit/Git/build endpoint using an external gitdir.
  The old Mutagen Two Way Safe sessions are retired; a One Way Safe
  sirgroup-to-Mac source backup is allowed, while mypc/cslab remain read-only.
  Checkpoint development on `dev/*`; reserve `main` for judged candidates.
- Trusted builds/QEMU run only from the sirgroup canonical path. Resources are
  under `2026OSImage-Pub/.local`; the pinned container has manifest
  `8d501be5…` + config `60e9bfa0…`. CSLab is read-only historical fallback.
- Use the pinned offline contest container, QEMU 9.2.1, 8GiB, 8 vCPUs,
  official images, `-snapshot`, and the exact 3,000-second official limit.
- Do not change official tests/images/markers/clocks/CPU count. No unapproved
  push, OJ retry, destructive cleanup, or performance trade against correctness.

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

Old two-way Mutagen sessions are retired.  Sirgroup is the sole source/Git/build
endpoint; Mac receives a one-way-safe source backup, and mypc/cslab are archives.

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
