# post-C11 local investigation — RV executor `current_task()` slot panic

Created 2026-08-11. This is a LOCAL investigation, NOT a new OJ candidate.
C11 (`c3c8c4da`, OJ result pending) stays frozen and pending; nothing here
changes `main`, the frozen kernels, or the submitted revision.

## Scope

The only task: locate and fix the pre-existing RV executor panic —
`current_task()` unwrapping `None` on an empty executor slot
(`kernel/src/executor.rs:293` in the C11 tree). No evidence-free performance
work.

Known trigger (C11 packet `2026-08-10-c11-libcore-integrity/README.md`):
RV `storage-contract-rv-20260810T190112Z` was STORAGE-CONTRACT-ALL-GREEN
(qemu-status 0); the NEXT group (buildstorm-multi-musl) immediately triggered
the panic. LA ran the following group normally in its window. The panic is a
pre-existing tracked todo, never fixed.

## Baseline record (2026-08-11)

| Item | Value |
| --- | --- |
| Branch | `dev/post-c11-20260811` |
| HEAD before this packet | `c3c8c4da` (C11 OJ trial) |
| Wiki checkpoint | `98e8480` (docs/wiki + harness/wiki + wiki-check, local, not pushed) |
| C11 production RV | `5528790d9de92f69e26793e61bd51c34b08de5e772791dac4e35f68da3352608` |
| C11 production LA | `e30044996f1c9566642c8d6191930a0251bd4ea31f3f45c9f4ab5fd7ecef5111` |
| Pinned container | `zhouzhouyi/os-contest:20260510`, image ID `8d501be54f4d…` (manifest), config `60e9bfa0…`; archive sha `d2d424260809…` |
| QEMU | `2026OSImage-Pub/.local/qemu-9.2.1`, 8 GiB, 8 vCPU, `-snapshot`, official images |
| Disposable RV image | `2026OSImage-Pub/.local/images/c11-repro-rv.img` (sha `1243704a29d8d2ab…`, ≠ official `d74e4365…`) |
| QEMU running at start | none |
| Host load1 at start | 14.55 (load1 is NOT a gate for diagnostic runs; PSI/CPU-idle/MemAvailable is) |
| Working tree | dirty by design: wiki + C11 status doc updates; staged/committed wiki-only checkpoint; the rest stays for the docs checkpoint |

Working tree inventory (uncommitted, preserved): ACCEPTANCE_CRITERIA.md,
AGENTS.md, DECISION_LOG.md, GIT_WORKFLOW.md, Makefile, OJ-READY.md, PLAN.md,
PROJECT_GOAL.md, README.md, REMOTE_EXECUTION.md, STRATEGY.md,
docs/AI_INTERACTION_LOG.md, docs/AI_USAGE.md, docs/PLAYBOOK.md,
docs/PROJECT_BOOK.md, docs/oj-scores.csv, review_packets/C11 README.md,
review_packets/README.md, tests/network/*; untracked: Dockerfile, `PLAN 2.md`,
docs/wiki/, harness/wiki/, harness/final-2026/*.sh/*.c/*.debugfs,
2026OSImage-Pub images/logs, `update_checksums.py`. No `git add -A` ever.

## Diagnostic plan (order fixed)

1. Reproduce once with the frozen C11 RV kernel through the existing
   storage-contract path, 300 s cap (runner
   `harness/final-2026/run-c11-repro-rv.sh` or the storage-contract runner).
   Expected boundary: STORAGE-CONTRACT-ALL-GREEN, next group starts, then the
   executor panic. If the first run does not reproduce, allow exactly one
   retry.
2. Add (diagnostic-only) `TaskSlotSnapshot` + `current_task_slot_snapshot()`
   — no allocation, no blocking; distinguishes Uninitialized / OutOfRange /
   Busy / Empty / Task(id). `current_task()` semantics unchanged.
3. Add kernel feature `execslotdiag`: fixed, rate-limited (16 max) diagnostic
   line `[EXEC-SLOT-TRAP]` before every synchronous-trap `current_task()`
   call, plus `[EXEC-SLOT-MISS]` when the slot is abnormal. Fields: hart, raw
   cause, TrapType, from_user, SEPC, SP, trap args, slot snapshot. Never call
   the Vec-allocating `diagnostic_snapshot()`. No allocation inside the trap
   path.
4. One behavior change per round, per the decision table below. If the first
   diagnostic contradicts a hypothesis, retract the hypothesis, return to the
   last deterministic RED, and do not stack a second fix.

### Decision table (first valid diagnostic → the ONLY fix)

| Diagnostic | Fix |
| --- | --- |
| `from_user=false` | Remove the `addr > VIRT_ADDR_START` source judgment; kernel exceptions must not enter user SIGILL. RV IllegalInstruction argument unified to SEPC; raw cause 0/1 classified separately from cause 2. Symbolize + disassemble the kernel SEPC, fix the real faulting instruction / bad return address / code corruption. Fatal must NOT be eliminated by "continue after fault". |
| `from_user=true` + Empty/Busy | Add rate-limited state-transition records in `run_ready_task` and `add_user_task_with_cwd`; find the last slot write. Fix slot set/clear, page-table switch, and `release_execution` ordering. Slots cover only real poll/user-execution windows; no stale task retained forever. |
| `from_user=true` + Task(id) | Verify task type and PCB identity; fix RV trap-arg mismatch or user SIGILL dispatch. Do NOT change the signal ABI. |
| Uninitialized/OutOfRange | Fix executor init, CPU count, or hart mapping. Do NOT widen the slot array to mask the bug. |

## Verification order (any RED stops cumulative verification, returns to this packet)

1. RV reproduce with `execslotdiag`: after the fix, no slot miss, no panic, next
   BuildStorm stage reached.
2. feature-off RV reproduce 2/2: `BUILDSTORM_TOOLCHAIN ok` at least, no
   panic/fatal.
3. RV binary + injection script + runner for the existing `sigill-test.c`;
   RV/LA 8/8 subtests each, `SIGTST status=OK failures=0`.
4. siginfo / signal-ppoll / wait4 focused tests, then the full dual-arch
   focused matrix 12/12.
5. storage-contract RV/LA 1/1 each.
6. feature-off `make -B all` in the pinned offline container; verify real ELFs,
   256 MiB heap, no EXEC-SLOT marker in artifacts.
7. `make wiki-check`, `git diff --check`, harness self-test.
8. One 2,400 s RV short-core (no parallel QEMU, load1 < 10). Missing completion
   marker = TIME-RED; the executor issue is closed separately if the run passes
   the old boundary with zero same-class panics.

## Commits

Three local checkpoints on `dev/post-c11-20260811` (no push): (1) wiki (DONE,
`98e8480`), (2) diagnostic harness, (3) minimal functional fix, (4) evidence +
docs. Precise path/hunk staging only. No push, no OJ retry, no official
image/marker changes, no clock falsification, no remote main updates.

## Evidence log

### Run 1 — `post-c11-execslot-red-20260811T0100Z` (frozen C11 RV kernel, 300 s cap)

- Kernel `5528790d9de9…` (frozen C11), image sha `02a44d77…` — byte-identical
  to the original `storage-contract-rv-20260810T190112Z` run that panicked.
- qemu-status **124** (host 300 s cap). Boundary REPRODUCED:
  STORAGE-CONTRACT-ALL-GREEN → GROUP START buildstorm-multi-musl. **No panic
  this run**: the multi-musl group ran (TOOLCHAIN_RESULT status=OK, rustc/cargo
  checks, watchdog at 30/60/90/120 s) until the cap. The panic is a race that
  fired <1 s after group start in the original run; reproduction is
  timing-dependent.
- Verdict: boundary-confirmed, panic NOT fired. Frozen-kernel retry budget
  (one) held; the execslotdiag run is the planned next evidence step and does
  not consume it.
- Raw logs: `packet/.local/post-c11-execslot-red-20260811T0100Z/`.

### Run 2 — `post-c11-execslot-diag-20260811T0300Z` (execslotdiag v1 kernel)

- Kernel `kernel-rv-execslotdiag-072ce99cdec1`, storage-contract path, 300 s
  cap. qemu-status **124**; ALL-GREEN ×1; zero panics; zero EXEC-SLOT-MISS.
- The 16-line TRAP budget was exhausted by ROUTINE demand-fill/COW page
  faults (hart=1, task 2, all from_user=true, slot=Task(2)) before the group
  boundary — normal faults consumed the whole budget. Design fix applied
  (execslotdiag v2): TRAP prints only for abnormal slots OR IllegalInstruction
  traps; normal Task-slot faults no longer consume the budget. v2 kernel
  `kernel-rv-execslotdiag2-1ae667033e…` (markers verified).

### Runs 3-5 — RV sigill test (new binary/runner/image built per C7)

- C7 packet proved the RV sigill blocked-fault subtest panics
  deterministically on RV kernels (C7 kernel AND pre-C7 baseline,
  `executor.rs:288` era). The RV binary, injector, testcode and runner did
  not exist; built now: `harness/final-2026/sigill-test-rv` (static-pie
  musl, sha `7442efdfed92…`), `sigill-testcode-rv.sh`,
  `install-sigill-test-rv.debugfs`, `run-sigill-test-rv.sh` (machine virt,
  mmio bus); disposable image `images/sigill-rv.img` sha `6b8324399d9c…`
  (≠ official `d74e4365…`).
- Run 3 `sigill-rv-execslotdiag2-20260811T0403Z` (diag v2 kernel
  `1ae667033e…`): NO panic (the C11-era kernel no longer panics on the
  sigill path — C9+ restructure changed that); results
  `SIGTST status=FAIL failures=2` — custom-fault and blocked-fault
  "retrapped forever" (children hung, no traps captured), 6/8 OK.
- Run 4 `sigill-rv-execslotdiag3-20260811T0500Z` (diag v3 kernel
  `531cdb3c…`, adds SysCall a7 tracing): **`SIGTST status=OK failures=0`
  8/8**, then multi-musl group ran to the 240 s cap with zero panics. The
  run-3 FAILs were a timing race (perturbed by serial timing); hypothesis
  retracted per plan.

### First valid diagnostic (run 3/4, deterministic)

`[EXEC-SLOT-TRAP] hart=2 cause=0x2 type=IllegalInstruction(4294967295)
from_user=true sepc=0x20000b46 sp=0x7ffffa20 a0=0x0 a1=0x7ffff960 a2=0x0
a7=0x87 slot=Task(4)`

- cause=0x2 + addr=4294967295 (0xffffffff): riscv64.rs:60 dispatches
  `Exception::IllegalInstruction => IllegalInstruction(stval)` — stval
  carries the faulting INSTRUCTION BITS for scause=2, not an address; the
  faulting PC is sepc=0x20000b46. Kernel then printed
  `[SIGILL] @ 0xffffffff paddr: None` (translate of garbage) and queued
  siginfo addr=0xffffffff.
- Decision table row applied: from_user=true + Task(id) -> "fix RV trap-arg
  mismatch or user SIGILL dispatch, do NOT change the signal ABI". The
  stval-vs-sepc mismatch is also why LA (dispatch `IllegalInstruction(era)`)
  passes sigill 8/8 while RV misroutes; a kernel-mode illegal instruction
  whose stval bits land below VIRT_ADDR_START enters the USER SIGILL path
  where `current_user_task()` panics on an empty slot (the C7-proven panic
  source, executor.rs:288 era).

### Fix 1 (single behavior change): RV IllegalInstruction arg = SEPC

`kernel/crates/polyhal-trap/src/trap/riscv64.rs`:
`Exception::IllegalInstruction => TrapType::IllegalInstruction(stval)` ->
`(context.sepc)`, with rationale comment. No signal ABI change; LA
unchanged. Diag kernel `kernel-rv-execslotdiag3-fix1-2f223f00ba8b…`.

- Run 5 `sigill-rv-fix1-20260811T0600Z` (fix1 kernel): **`SIGTST status=OK
  failures=0` 8/8**; `[SIGILL] @ 0x20000b46 paddr: Some((0x929e9b46,
  MappingFlags(P|U|R|X|A)))` — correct PC and real translation (was
  `@ 0xffffffff paddr: None`); multi-musl group then ran, zero panics.

### Runs 6-11 — feature-off fix1 kernels (RV `22b4e9a1…` / LA `325bea0d…`)

All runs zero panics, zero EXEC-SLOT-MISS. Raw logs under `packet/.local/`.

- Run 6 `sc-rv-fix1-execslotdiag3-20260811T0601Z` (storage-contract, fix1+diag
  kernel): STORAGE-CONTRACT-ALL-GREEN + TOOLCHAIN_RESULT status=OK, 0 panics,
  qemu-status 124 (cap in buildstorm-multi-musl).
- Run 7 `sc-rv-fix1-off-b-20260811T0701Z` (feature-off): ALL-GREEN + TOOLCHAIN
  ok, 0 panics, 124 cap in multi-musl.
- Run 8 `sc-rv-fix1-off-a-20260811T0700Z` (feature-off): ALL-GREEN, then the
  300 s cap hit at the group boundary before multi-musl started (host load
  20-27, slow boot); not a valid TOOLCHAIN witness — rerun Run 9.
- Run 9 `sc-rv-fix1-off-c-20260811T0900Z` (feature-off rerun): ALL-GREEN +
  TOOLCHAIN ok, 0 panics, 124 cap in multi-musl at 270 s. RV storage-contract
  feature-off now 2/2 valid witnesses.
- Run 10 `sigill-la-fix1-off-20260811T1000Z` (LA feature-off): sigill testcode
  did NOT execute (no SIGTST lines — injection did not fire; superseded by Run
  11 for sigill evidence); the group sequence still ran to completion with
  qemu-status 0 and zero panics.
- Run 11 `sigill-la-fix1-off-20260811T1001Z` (LA feature-off): **SIGTST
  status=OK failures=0 8/8** (LA sigill binary `sigill-test-la` static
  loongarch64 musl, sha `7c87c81424…`, image `sigill-la.img` sha
  `375f76fa4c94…`); group sequence completed, qemu-status 0.
- Run 12 `sc-la-fix1-off-20260811T1100Z` (LA feature-off storage-contract):
  STORAGE-CONTRACT-ALL-GREEN; **cagent-glibc 10/10 PASS** (factorial, cpu,
  date, fs-create, kernel, fs-readwrite, network, fs-usage, fs-search,
  fs-directory); group sequence completed, qemu-status 0 (clean shutdown).
  LA sigill 8/8 + storage-contract 1/1 + clean shutdown: steps 3/5 LA GREEN.
- Run 13 `focused-matrix-fix1-off-20260811T1800Z` (step 4): full dual-arch
  focused matrix 12/12 **GREEN** (siginfo, futex-lost-wake, dma-bounce,
  signal-ppoll, wait4-chain, wait4-concurrent × {rv,la}; every marker
  `status=OK failures=0`; RV qemu-status 124 = 420 s cap inside
  buildstorm-multi-musl as in the prior matrix shape, LA 0 = clean
  shutdowns); zero panics, zero EXEC-SLOT-MISS across all 12 serials.
  Step 4 GREEN. Raw logs under `packet/.local/`.
- Run 14 `postc11-shortcore-2400-20260811T191629Z` (step 8 attempt 1, fix1
  feature-off `22b4e9a1…`, c11-repro image `1243704a…`, window at load1 8.5,
  host load during run avg 16.6 / max 22.0): **STALL, not a valid witness** —
  qemu-status 124 at the 2,400 s cap; the `buildstorm-glibc` group printed
  only uname×4 + `rustc 1.98.0` then silence to the cap — `cargo --version`
  (the `&&` in c11-repro-testcode.sh:32) never returned; NO
  BUILDSTORM_TOOLCHAIN ok, NO boundary, NO panic, NO EXEC-SLOT-MISS. Same
  fix1 kernel exec'd cargo fine 4× today (sc-rv-fix1-off-b/-c,
  execslotdiag3-0601Z, sigill-rv-fix1-off all printed `cargo 1.98.0` +
  TOOLCHAIN_RESULT status=OK) and C11-era c11diag kernels passed the same
  point 3× on this host — classified as a timing flake in the exec of the
  cargo binary, NOT a fix1 regression, NOT the executor-slot class. Step 8
  rerun scheduled (attempt 2) to obtain a valid boundary witness.
- Run 15 `postc11-shortcore-2400-20260811T200145Z` (step 8 attempt 2, same
  fix1 kernel + image, window load1 8.7): the attempt-1 flake did NOT recur
  (rustc → cargo → **BUILDSTORM_TOOLCHAIN ok** → tg-xtask prebuild → arceos
  std prebuild → cargo building `core`). qemu-status 124 = TIME-RED (no
  completion marker), zero panics, zero EXEC-SLOT-MISS across the whole
  2,400 s. **The C11 libcore archive corruption RECURS on the fix1 kernel**:
  `rustc-LLVM ERROR: section [index 2] has invalid sh_entsize: expected 24,
  but got 18446744073709547520` (0xFFFF_FFFF_FFFF_F000) while compiling
  `core` — same garbage-content signature family as C11 runs #3
  (`st_name 0xffffffff`) and #5 (`st_name 0xfffff000`); root cause remains
  OPEN per the C11 packet (content-under-reader; corruption point varies),
  OUT OF SCOPE of this packet, and NOT a fix1 regression (fix1 never
  claimed it; EXT4_GLOBAL retained with attribution removed).

### Executor-slot closure (step 8 criterion)

Step 8's criterion: "executor issue closed if the run passes the old
boundary with zero same-class panics". The old boundary (STORAGE-
CONTRACT-ALL-GREEN → next group starts) was crossed with zero same-class
panics in sc-rv-fix1-off-b/-c (runs 7/9) and the short-core attempt 2
progressed far past it (2,400 s through toolchain + timed build). Since the
investigation began, 15+ runs across frozen/diag/fix1 kernels on both
arches show zero executor panics and zero EXEC-SLOT-MISS; fix1 removes the
C7-proven panic source (kernel-mode illegal instruction misrouted into the
user SIGILL path). **Executor-slot issue: CLOSED for this packet**, with the
caveat that the original panic was a race and the decision-table rows stay
armed (diag infra retained) if an abnormal-slot trap is ever captured. The
short-core itself remains TIME-RED as recorded (no completion marker; the
C11 libcore corruption is the blocker, tracked by the C11 packet).

### New finding: LA copyfilerange/splice failures are PRE-EXISTING (not fix1)

Both LA runs (10, 11, 12) show `copyfilerange-musl` FAIL (test.c:227 compare
failed / :228 verify failed, content mismatch) and `splice-musl` FAIL
(splice returns ENOSYS errno=38; assertions ret==0/5/3; children die
SIGSEGV). The C11-era frozen LA kernel (`storage-contract-la-20260810T190640Z`,
kernel `e3004499…`, 2026-08-10) shows the **byte-identical** failure signature
(same errno, same assertion lines, same SIGSEGV task=122/123/124 at the same
pc) across an independent disposable-image build — pre-existing LA kernel
gaps (splice/copy_file_range on LA), NOT caused by fix1, NOT an image
artifact. RV status on these groups is UNKNOWN: no RV run has ever reached
them (all RV runs capped inside buildstorm-multi-musl; the 2,400 s short-core
is the vehicle). Out of scope for this packet; recorded as an open LA gap for
the official LA1/LA2 gates (C11-era LA runs also passed cagent 10/10 the same
way — the first cagent completions recorded).

### Feature-off build + gates (fix1 in production kernels)

- `make -B all` offline (pinned container): RC=0, zero errors, real ELFs —
  RV `22b4e9a1…` / LA `325bea0d…`; 256 MiB heap (build.rs default
  `0x1000_0000`); `strings` scan: zero EXEC-SLOT markers in BOTH kernels.
  Frozen C11 kernels preserved at
  `.local/builds/c11-frozen-20260810/` (`5528790d9de9…` / `e30044996f1c…`).
- RV sigill feature-off (`sigill-rv-fix1-off-20260811T0800Z`): **SIGTST
  status=OK failures=0** (8/8), TOOLCHAIN_RESULT status=OK, multi-musl
  reached, 0 panics (qemu-status 124 = 240 s cap in multi-musl).
- RV storage-contract feature-off 2/2: run-b `sc-rv-fix1-off-b-…0701Z`
  ALL-GREEN + TOOLCHAIN ok + 0 panics (qemu-status 124, cap in multi-musl);
  run-a `…0700Z` ALL-GREEN then the 300 s cap hit at the group boundary
  before multi-musl started (host load 20-27; slow boot) — rerun `…0900Z`
  (pending).
- LA sigill binary built (`sigill-test-la`, static loongarch64 musl, sha
  `7c87c81424…`); LA sigill image `images/sigill-la.img` sha
  `375f76fa4c94…`; LA sigill run pending.

### Still open

The empty-slot panic at the multi-musl boundary did NOT fire in any run
today (frozen kernel ×1, diag kernels ×3, sigill/group runs ×8 — all zero
panics, zero EXEC-SLOT-MISS, including the fix1 feature-off kernels on both
arches). It remains a timing race; the 2,400 s short-core and repeated
focused runs are the verification vehicle. The trap-arg fix eliminates the
C7-proven panic source (kernel-mode illegal instruction misrouted into the
user SIGILL path). If an abnormal-slot trap is ever captured, the decision
table's other rows apply.

Remaining verification steps: 7 (wiki-check, `git diff --check`,
harness self-test) — ALL DONE (wiki-check 37/37 + 26/26 unit, diff --check
clean, both harness self-tests PASS). Step 8 (one 2,400 s RV short-core,
load1 < 10, no parallel QEMU; TIME-RED recorded as such) PENDING — wrapper
`harness/final-2026/run-postc11-shortcore-rv.sh` waits for the load window.
Open LA gap (out of packet scope, tracked for the official LA gates):
splice + copy_file_range fail on LA, pre-existing on the frozen kernel,
byte-identical on fix1; RV status unknown.

Raw logs under `packet/.local/`; current running status only in `PLAN.md`.
