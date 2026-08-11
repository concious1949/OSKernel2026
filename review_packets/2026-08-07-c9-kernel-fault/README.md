# C9 kernel memcpy fault and BuildStorm unlock — evidence (2026-08-07, active)

Goal: close the C8 verdict's remaining blocker — the kernel-level freeze of
the arceos-std build (`Compiling ax-io`, dual-arch) — by fixing the
supervisor-mode page-fault classification (freeze anatomy) and the C239
virtio sector fallback (suspected phys/virt site), then re-running the
faithful xtask and the official BuildStorm RV ladder.

## Provenance

- C8 trace-free source snapshot (uncommitted tree, no .git at the sync
  endpoints): `snapshot/c8-kernel-source.tar.gz` sha256
  `8907b633f832f2e58ff41c14ee4aeef5c1da666f4882f7bd6523eb967d970944`.
  This is the state that produced RV `95fe1687…` / LA `6817a526…` (C8
  verdict, 2026-08-07).
- Trusted endpoint: cslab (this machine; hostname ubuntu; no ssh alias).
  Pinned offline container `zhouzhouyi/os-contest:20260510`
  (id `60e9bfa0ecdc…`, verified by harness), QEMU 9.2.1 root
  `/home/yxzhang/qemu-9.2.1-final-2026`, official assets
  `/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8`.
- Official inputs: source `b5ec6ef8497e…`, tree `48bf203392eff…`, platform
  total 3,000 s. No official test/image/marker/clock/CPU changes.

## C9 findings so far (from C8 packet and monitor dumps)

1. Freeze anatomy: wait chain `tg-xtask read(fd=10) <- tee; cargo
   futex/ppoll; rustc rt_sigpending/futex`; SIE/timer dead, WFI loop, QEMU
   0% — a kernel-level freeze, not a guest hang of userspace.
2. Monitor dump of the frozen hart: `scause=13` (load page fault) at
   `sepc=0xffffffc08029976a` = `memcpy` (compiler_builtins), with
   `stval=0x24c001000` held in x25 — the kernel's memcpy read from a RAW
   PHYSICAL address (direct-map VA would be `0xffffffc0_00000000+offset`).
   The monitor-dump RA (`0xffffffc080272fbc` = ext4_fopen, lwext4_rust) is
   NOT conclusive: by dump time the hart had moved on (spinning in
   `ext4_mount_lock`), so sepc/scause/stval are the stale exception site and
   RA/GPRs are post-mutation. C9 must capture the fault-time trap frame.
3. Two definite code defects (see `runs/` and source refs):
   - `kernel/kernel/src/main.rs` `kernel_interrupt`: user/kernel fault
     classification by `current_task()` downcast type, not by trap source.
     A kernel-mode fault taken while a user task is in a syscall is fed to
     `user_cow_int` → demand-page retry → freeze. Must gate on
     `TrapFrame::from_user()` and make supervisor faults fatal with a
     structured record.
   - `kernel/driver/kvirtio/src/virtio_blk.rs` C239 fallback: advances the
     virtio sector `block_id` by `offset / PAGE_SIZE` (1 sector per page)
     instead of `offset / SECTOR_SIZE` (8 sectors per page); the write
     fallback does direct DMA on a caller buffer already proven
     non-contiguous (`dma_safe_slice` false); the read fallback's last
     resort re-enters the same cross-page direct DMA. C239's purpose was to
     eliminate exactly that DMA shape.

## Execution plan (C9)

1. PLAN.md: C8 CLOSED / C9 ACTIVE; C8 long section archived; packet + router
   updated. (Done in this packet.)
2. Trap fix (trap-fix-only kernel): `from_user()` gating + structured fatal
   record (scause/sepc/stval/GPR/stack/task/exe/syscall) + existing
   panic/shutdown. No kernel fault delivered as user SIGSEGV.
3. RV diagnostic build of the trap-fix-only kernel → fastest faithful
   `-smp 8` xtask reproduction → offline symbolication of the fault-time
   RA via the unstripped ELF → identify the true memcpy caller.
4. C239 forced-fallback deterministic red case first (RV + LA), evidence
   saved before any fix.
5. C239 fix: `offset / SECTOR_SIZE` advancement; independent single-page
   sector-aligned bounce per chunk; identical chunking on read and write;
   explicit fatal when even a single-page bounce cannot be allocated (no
   fallback to cross-page direct DMA).
6. Combined runs: trap-fix + fallback-fix faithful xtask RV `-smp 1` and
   `-smp 8` (rc=0, zero SIGSEGV, zero kernel fault, sized artifact);
   forced-fallback red/green closes the C9 causal chain. If the memcpy
   fault persists, add the pointer invariant (lwext4 cache pointer must be
   direct-map VA) at the boundary the captured RA names; never blind-OR
   `VIRT_ADDR_START` at the lwext4 consumer.
7. Probe removal (single grep of the tag), dual-arch `make -B all` in the
   pinned container, dual-arch contract regression (siginfo/futex/DMA/
   signal/process), official RV (QEMU 9.2.1, 8 vCPU, 8 GiB, 3,000 s):
   TOOLCHAIN/MINIBUILD/COMPILE all ok=true and size check green.

## Verification thresholds (C9)

- User page faults and C7 siginfo tests keep working; a controlled kernel
  raw-address fault prints the structured fatal marker and shuts QEMU down
  cleanly (no spin).
- Forced-fallback C239 RV + LA read/write tests green per sector, tail, and
  guard.
- Faithful xtask RV `-smp 1` AND `-smp 8`: rc=0, zero SIGSEGV, zero kernel
  fault, non-zero sized artifact.
- Official-form RV run: all three BuildStorm markers ok=true, size check
  passes.
- C9 probes removed; generic kernel/user fault classification retained.
  RV blocked-fault panic (executor.rs:288 `current_task()` None) remains a
  separate tracked todo — not folded into C9.

## Constraints

- lwext4 C changes (if any) rebuild via the existing build.rs in the
  offline build; record RV/LA archive and final ELF hashes each build.
- Candidate stays uncommitted/unpushed; any commit/push/OJ action needs
  separate authorization.

## C9 progress log (2026-08-07)

- diag-trapfix-smp8: FIRST structured kernel-fault capture (see
  runs/diag-trapfix-smp8/README.md). sepc=sys_sigprocmask+0x13a,
  stval=0x200124130 (user VA), ra=syscall dispatch, task /bin/sh a7=0x87.
  Root class: UserRef raw user-VA deref (useref.rs). Clean shutdown, no
  freeze.
- DECISION (plan step-6 mechanism): `fixup_kernel_fault()` — kernel faults
  under a valid user VMA (U + required flags) are demand-page/COW-fixed and
  retried (the pre-C9 behavior the build depends on); everything else is the
  structured fatal. Deviation from plan step 2's letter, recorded in
  runs/diag-trapfix-smp8/README.md and PLAN.md.
- kernel-rv-trapfix2 (fixup added) sha256 `062ccf62a123…`; diag-trapfix2-smp8
  running: >750s with zero kernel faults (previously died ~100s at the first
  rt_sigprocmask). Result pending.
- C239 fallback fix DESIGNED and written (not built; the forced-fallback red
  evidence must come first): `fallback_chunk()` = ≤1 page, sector-aligned,
  ≥1 sector; request id advances by offset/SECTOR_SIZE; independent
  single-page bounce per chunk; explicit panic when even one page cannot
  bounce (no direct cross-page DMA); read/write symmetric; write bounce
  zero-filled so a partial last sector does not carry stale payload. Test:
  harness/final-2026/dma-fallback-test.c (forces the fallback by
  checkerboarding the frame allocator: consume free frames, munmap every
  other page — no 2-page run remains, single frames plentiful).
- Plan step 7 (virtio dma_alloc/dealloc accounting) CLOSED with static
  evidence: `Dma::new` is called only for queue ring buffers (3/queue;
  virtio-drivers queue.rs:583/598/599); queues live for driver lifetime so
  `dma_dealloc` never fires in practice; the retain unit mismatch
  (page-number range vs raw-address elements, virtio_impl.rs:36-42) is
  latent-only. Per the plan's condition, NO fix.
- Disk incident: root fs hit 100% (user's own data filled it); the old
  preliminary-round docker image `oskernel-final-filtered-current:20260718`
  was deleted with user authorization; 15G free. Disposable test images are
  created per run and deleted after; c8-rv.img (15G) retained for xtask
  repros.

## Freeze reclassification (2026-08-07, diag-freeze-anatomy)

- diag-trapfix2-smp8: ZERO kernel faults, ZERO SIGSEGV; build passed the C8
  freeze point (`Compiling ax-io`) then froze at 1275s with no fatal record.
- diag-freeze-anatomy (trap-fix kernel + QEMU HMP monitor dump): frozen
  CPU#0 pc=0xffffffc080223964 = `AsyncTask::exit_code`+0x34
  (kernel/kernel/src/tasks/task.rs), ra=`Executor::run`+0x34a, stvec=
  kernelvec, scause=0x8000000000000005 (S-timer interrupt taken), SIE=1.
  Disassembly: `lb a5,0(a0); bnez a5,loop; ... amoor...` — a busy-wait on
  the task's signal byte inside exit_code, called from the executor reap
  poll. The signal never clears because its consumer is stuck in the
  userspace wait chain (C8 anatomy: tg-xtask read(10) <- tee; cargo
  futex/ppoll; rustc rt_sigpending/futex) — the timer interrupts fire but
  the handler's work (watchdog print) is blocked behind the spinning hart's
  lock. PLAN step 6 RECLASSIFICATION: independent wait-chain liveness
  (executor reap-spin), NOT phys/virt corruption. The C9 page-fault family
  is closed (fatal + fixup, zero faults observed).
- Next: C239 forced-fallback red/green (independent contract) proceeds;
  the liveness item gets its own diagnostic (which task's signal is stuck,
  which consumer holds the chain).

## Session close (2026-08-07): liveness is the critical path

- The C9 page-fault family is CLOSED with evidence (structured fatal
  capture + fixup; zero faults in the trapfix2 runs; the C8 freeze point
  passed).
- The freeze/exec-hang family is RECLASSIFIED (plan step 6) as executor /
  timer liveness: (a) ax-io freeze: CPU#0 spins in the pcb-lock Mutex
  inside AsyncTask::exit_code, called from Executor::run (diag-freeze-
  anatomy/monitor-dump.txt); (b) forced-fallback test exec hang: DBG
  markers localize the hang to the exec of the 565600-byte static test
  binary (3 of 4 runs, fresh and xtask images alike); CPU#0 monitor dump
  shows Executor::run idle wfi/poll with a pending S-timer (scause
  0x8000000000000005) (red-fallback-rv/monitor-dump.txt).
- C239 fallback fix (sector-accurate chunking, virtio_blk.rs) is WRITTEN
  and compiles with the trapfix tree; its forced-fallback red/green
  evidence is BLOCKED by the liveness (the guest cannot reliably exec the
  test). The combined xtask reruns and the official RV run are likewise
  blocked.
- LA trapfix-only kernel built (06c14ca2…, la64 from_user via PRMD PLV).
- dma_alloc/dealloc accounting closed (no fix per plan step 7).
- NEXT: the executor liveness root cause — which lock owner never
  releases / why a hart's idle poll never picks up the runnable task /
  the per-hart timer-wfi interplay — from the two monitor dumps above.
- Housekeeping: c8-rv.img restored to the xtask testcode; disposable
  images deleted; 15G free.
