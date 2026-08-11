# Agent Progress Archive — OSKernel 2026 Final

> Archived on 2026-07-23.  Current status and execution order now live only in
> `PLAN.md`; repository rules remain in `AGENTS.md`.  This file is preserved as
> historical evidence and must not be used as the active queue.

Updated: 2026-07-22 23:59 KST (official CAgent G3 green; BuildStorm G4 active)

## Current state

- Phase: **capture the dual-architecture BuildStorm red baseline, then close
  functional G4 before any performance tuning.**
- LA kernel: `7edebf99cc7b9fdecce28bb34cf22734b133591caeeb165fc30d31a2335ca3d5`
- RV kernel: `6c4cbcb9cd76fc12db7e5b158f49b8bcb26ebee7f71bd9c2b4d81cd5a5af3aca`
- mincore: **FIXED** — real page-table-based residency, no hard 4 GiB cutoff
- mmap-trace/pf-trace/SIGSEGV/fatal-signal prints: **GATED** behind `loader_trace_enabled()`
- TCP focused gate: **6/6 runs PASS**
- Four-way runtime matrix: **36/36 PASS** (LA/RV × smp=1/8, 9 tests each, normal shutdown)
- LKG kernels preserved at `~/oskernel-artifacts/lkg-kernels-20260722/`
- Official CAgent: **LA 10/10 in 33s ✅ | RV 10/10 in 34s ✅** — F2/G3 complete
- Official serial SHA256: LA `7a75f8f9...47bfd`; RV `051cc2cc...986fd`
- Planning estimate: **66% complete, 34% remaining (±5)**
- BuildStorm: **functional red**; LA currently reports toolchain/minibuild fail
  and compile `rc=127`, while a final-kernel RV baseline still needs sealing
- Final evidence:
  `~/oskernel-artifacts/mincore-fix-evidence-20260722/final-evidence.txt`

## TCP EOF Goal — COMPLETED (2026-07-22)

### Harness fixes (Phase 1)

`harness/final-2026/tcp-close-test.c` — complete rewrite addressing all reliability issues:
- Removed unused `eof_seen` variable
- Fixed use-after-free: post-EOF recv before `free(buf)`
- Saved `errno` before `close`/`kill`/`waitpid` cleanup in all tests
- `write_all()` helper with loop for short-write resilience
- Checked return values of `bind`, `listen`, `accept`, `fcntl`, `select`, `getsockopt`, `setsockopt`, `inet_pton`
- Pipe-based handshake (`pipe` + `select` with 10s timeout) replacing fixed `usleep`
- Test C nonblocking EOF: poll loop with 5s deadline, tolerates transient EAGAIN
- Spaced-apart ports (19999, 20999, 21999) to avoid kernel ephemeral-port collisions
- `getsockopt(SO_ERROR)` made non-fatal (kernel does not implement it)
- Cross-compiled with `-static -O2 -Wall -Wextra -Werror` on both LA64 and RV64 — clean

`harness/final-2026/tcp-close-testcode.sh`:
- Uses "buildstorm" marker group (matches filename `buildstorm_testcode.sh`)
- END marker emitted unconditionally; exits with real test exit code

`harness/final-2026/run-tcp-close-la.sh` and `run-tcp-close-rv.sh`:
- RV uses `-machine virt -bios default`, `virtio-blk-device`, `virtio-net-device` (official shape)
- LA uses `virtio-blk-pci`, `virtio-net-pci`
- Matcher checks `initproc watchdog: group buildstorm finished ... (exited, code 0)`

### Focused gate results (Phase 2, cslab QEMU 9.2.1, contest container)

| Run | QEMU | Results | Log SHA256 |
|-----|------|---------|------------|
| LA smp=1 | 0 | 3/3 PASS, exit 0, no panic | `aea6c2b6...f363` |
| LA smp=8 #1 | 0 | 3/3 PASS, exit 0, no panic | `0f6feba4...74bd` |
| LA smp=8 #2 | 0 | 3/3 PASS, exit 0, no panic | `66a34d1f...af80` |
| LA smp=8 #3 | 0 | 3/3 PASS, exit 0, no panic | `b18a0cc4...e339` |
| RV smp=1 | 0 | 3/3 PASS, exit 0, no panic | `323fec0b...0240` |
| RV smp=8 | 0 | 3/3 PASS, exit 0, no panic | `30a40acd...ad2e` |

All logs stored in `~/oskernel-artifacts/tcp-test-runs/` on cslab.

### Historical pre-fix CAgent diagnostic (LA, official image, -smp 8 -m 8G)

- Evidence: `d69becb8/logs/la-official-20260722T063628Z/`
- Serial SHA256: `df88b852...e4ca04`
- Kernel SHA256: `795af511...3d623`
- Script SHA256: `4be062a417119d9a2bc630e8eec782998aed37978644d4302a982641db117074` (verified)
- CAgent judge: `cagent fs-directory pass 6495` (1/10), all others 0/1 with exec_time_ms=0
- QEMU status: 124 (600s timeout); `grep` loaded 9 times and was the observed
  stall site in that pre-candidate run, not proof of a pipe-layer root cause
- BuildStorm: 0/4 (not reached before timeout)

### GNU grep / ET_DYN / mincore candidate — COMPLETED

The prior official run showed dynamic `/bin/grep` hanging in pipelines, but
later diagnostics also reproduced the hang on a regular file while BusyBox
pipe controls passed.  The earlier pipe-semantics root-cause claim is therefore
superseded.

The accepted shared candidate preserves ET_DYN load-bias/heap placement and
replaces the temporary unconditional `mincore` result with VMA coverage plus
page-table translation.  The LA/RV × `smp=1/8` runtime matrix is 36/36, and the
unmodified concurrent official CAgent group is 10/10 on both architectures.
The final evidence and its remaining cumulative-run caveat are recorded in
`review_packets/2026-07-22-mincore-fix.md`.

## TCP EOF/FIN fix (2026-07-22, historical)

### Root cause: yield-count pseudo-EOF in sys_recvfrom

`sys_recvfrom` in `kernel/kernel/src/syscall/socket.rs` used `had_data` +
`empty_retries` + `max_empty` to decide EOF:
- 200 retries before any data
- 5 retries after data flows (fast EOF for agent_lite)

This had no TCP FIN confirmation. A fixed yield count cannot distinguish
"peer sent FIN, connection is half-closed" from "peer is slow, data is
still in flight." This truncated delayed data (e.g., LLM streaming output
split across multiple writes with delays between them).

### Fix: TCP state machine owns EOF, syscall layer only polls

Three files changed:

1. **`kernel/kernel/src/syscall/socket.rs:303-335`** — Removed `had_data`,
   `empty_retries`, `max_empty`.  New loop:
   - `recv_from()` returns `Ok((Vec::new(), _))` → empty vec means queue
     drained AND `remote_closed` (peer sent FIN) → return `Ok(0)` (EOF)
   - `recv_from()` returns `Ok((data, _))` with data → deliver it
   - `recv_from()` returns `Err` + `is_closed()` → return `Ok(0)` (EOF)
   - `recv_from()` returns `Err` + NONBLOCK → return `EAGAIN`
   - `recv_from()` returns `Err` otherwise → yield and retry
   - NO counters, NO timeouts, NO agent_lite special cases

2. **`kernel/kernel/src/socket.rs:187-207`** — `readat()` (used by `read()`
   syscall): Added explicit empty-vec check for EOF from `remote_closed`.
   Added `is_closed()` fallback in error path.  Previously returned
   `EWOULDBLOCK` on any error without checking TCP state.

3. **`kernel/kernel/src/socket.rs:87-100`** — `Drop`: Changed from port-map
   cleanup to `self.inner.close()` so accepted sockets also signal FIN to
   peer.  Removed `DebugConsole::putchar(b'A')`.

### Cleanup

- Removed `DebugConsole::putchar(buffer[0])` from `readat()` (was leaking
  every single-byte read to UART)
- Removed `DebugConsole::putchar(b'A')` from `Drop` (diagnostic marker)
- Removed `use polyhal::debug_console::DebugConsole` import
- Removed verbose `sys_connect` debug log

### tcp_close_notify audit

`NetServer::tcp_close_notify` in `vendor/lose-net-stack-0.1.0/src/connection/mod.rs:127-142`
is **dead code** — defined but never called.  The active code paths
(`TcpConnection::close()` at tcp.rs:500-534 and `send_data()` FIN handling
at tcp.rs:248-279) handle loopback peer notification directly by port
lookup.  The dead function has a latent design risk (scans all TcpServers
matching only by peer address) but is not in any active code path.
Left untouched per minimal-fix directive.

### Why TcpConnection::recv_from() already had the right contract

`TcpConnection::recv_from()` (tcp.rs:474-485) already returns:
- `Ok((data, remote))` with non-empty data — when queue has data
- `Ok((Vec::new(), remote))` — when queue is drained AND `remote_closed`
  is true (peer sent FIN)
- `Err(EmptyData)` — when queue is empty and peer is still open

The old syscall layer added a SECOND layer of EOF detection (yield counts)
on top of this.  The fix removes the second layer and trusts the TCP
state machine.

### Reproducer

`harness/final-2026/tcp-close-test.c` — Extended with three tests:

**Test A (two-chunk delayed)** — The key red→green case:
1. Server accepts, sends chunk1 (4096 bytes of 'A')
2. Server sleeps 2 seconds (well beyond old 5-yield window)
3. Server sends chunk2 (4096 bytes of 'B'), then closes
4. Client reads until EOF, verifies 8192 bytes total
5. Client verifies chunk1 is all 'A', chunk2 is all 'B'
6. Client calls recv again → must return 0 (post-EOF)
- Before fix: empty_retries would trigger after 5 empty polls during
  the 2-second gap → chunk2 truncated → FAIL
- After fix: polls until FIN arrives → all data received → PASS

**Test B (nonblocking EAGAIN)**:
1. Nonblocking connect, recv with no data sent
2. Must return -1 with EAGAIN, NOT 0 (false EOF)

**Test C (nonblocking EOF)**:
1. Server sends data, closes
2. Client reads data, then sets NONBLOCK
3. Next recv must return 0 (EOF from FIN), not EAGAIN

Supporting files:
- `harness/final-2026/tcp-close-testcode.sh` — guest-side runner
- `harness/final-2026/install-tcp-close.debugfs` — debugfs injection script
- `harness/final-2026/run-tcp-close-la.sh` — LA64 QEMU harness
- `harness/final-2026/run-tcp-close-rv.sh` — RV64 QEMU harness

## Bash malloc crash — root cause and fix (historical)

### Root cause: LoongArch clone TLS argument order

The `malloc(): unaligned tcache chunk detected` error was caused by the LoongArch
`clone` syscall reading the TLS argument from the wrong register position.

On LoongArch Linux, the `clone` syscall argument order is:
```
clone(flags, stack, ptid, ctid, tls)
         r4     r5     r6    r7    r8
```
So `tls` is args[4], `ctid` is args[3].

The kernel previously used the common (RISC-V) order:
```
clone(flags, stack, ptid, tls, ctid)
```
So `tls` was read from args[3] (which is actually `ctid` on LA64).

### Fix: commit `08acf0e` (2026-06-28)

```
syscall: decode LoongArch clone tls argument correctly
```

### Verification (2026-07-22)

| Test | smp | mem | Result |
|---|---|---|---|
| `/usr/bin/bash --version` | 1 | 1G | GNU bash 5.2.37, exit 0 ✅ |
| Official CAgent script | 1 | 1G | Script starts, server + client launch |
| Official CAgent script | 8 | 8G | `fs-directory pass 6346`, no malloc crash ✅ |
| malloc/unaligned/tcache errors | both | both | **NONE** ✅ |

## Kernel changes applied (all in current working tree)

| File | Change |
|---|---|
| `kernel/kernel/src/syscall/mod.rs` | LoongArch clone TLS arg order fix (`08acf0e`) |
| `kernel/kernel/src/syscall/socket.rs:303-335` | **NEW**: Removed empty_retries; TCP-state-based EOF |
| `kernel/kernel/src/socket.rs:87-100` | **NEW**: Drop calls close(), removed DebugConsole |
| `kernel/kernel/src/socket.rs:187-207` | **NEW**: readat handles empty-vec EOF + is_closed() |
| `vendor/lose-net-stack-0.1.0/src/connection/tcp.rs:453-463` | recv_from returns empty vec when remote_closed |
| `vendor/lose-net-stack-0.1.0/src/connection/tcp.rs:248-279` | send_data delivers FIN as remote_closed + empty vec |
| `vendor/lose-net-stack-0.1.0/src/connection/tcp.rs:500-534` | close() sets remote_closed + pushes empty vec |

## cslab execution plan — COMPLETED (2026-07-22)

All steps completed.  Evidence stored on cslab:
- Final kernels: RV `6c4cbcb9...a3aca`, LA `7edebf99...ca3d5`
- Test logs: `~/oskernel-artifacts/tcp-test-runs/`
- Official CAgent: `~/oskernel-artifacts/official-cagent-la-20260722/` and
  `~/oskernel-artifacts/official-cagent-rv-20260722/`

## mincore fix — COMPLETED (2026-07-22)

### Root cause

The original `sys_mincore` filled every page below 4 GiB as unconditionally
resident (0x01) with a hard 4 GiB cutoff. This was a diagnostic hack, not
correct Linux semantics. GNU grep/glibc calls `mincore` via `malloc_trim`
and `heap_trim` to decide which pages to release; garbage residency data
caused glibc to make incorrect memory-management decisions that could
stall the dynamic loader or cause infinite scanning.

### Fix

Four source locations changed in `kernel/kernel/src/`:

1. **`syscall/mm.rs`** (`sys_mincore`): Replaced unconditional 0x01 fill +
   hard 4 GiB cutoff with:
   - `addr==0` → `EINVAL`; `length==0` → success (`0`)
   - `addr.checked_add(length)` overflow → `ENOMEM`
   - Round `addr` down to page boundary (Linux semantics)
   - For each page: check `MemSet` (VMA) coverage → `ENOMEM` if unmapped
   - For each mapped page: check `PageTable::translate()` → `0x01` if PTE
     present, `0x00` otherwise
   - Uses `pcb.lock()` for MemSet access + lockless page table translation

2. **`syscall/mm.rs`** (debug gating): All `[mmap-trace]` println! calls
   gated behind `loader_trace_enabled()` (controlled by `/.loader_trace`).

3. **`user/mod.rs`** (debug gating): `[pf-trace]` and `[SIGSEGV]` prints
   gated behind `loader_trace_enabled()`.

4. **`user/signal.rs`** (debug gating): `[fatal signal]` print gated
   behind `loader_trace_enabled()`.

### Promoted build evidence (cslab, contest container, 2026-07-22)

- `make -B all` succeeded, network disabled
- `kernel-rv`: RISC-V64 ELF,
  `6c4cbcb9cd76fc12db7e5b158f49b8bcb26ebee7f71bd9c2b4d81cd5a5af3aca`
- `kernel-la`: LoongArch64 ELF,
  `7edebf99cc7b9fdecce28bb34cf22734b133591caeeb165fc30d31a2335ca3d5`
- The earlier `e0c5d075...0354` / `4eb6b31c...b15b` validation builds are
  superseded by these promoted official-run kernels.

### Four-way runtime matrix (QEMU 9.2.1, official images)

| Config | Tests | Time | Shutdown |
|--------|-------|------|----------|
| LA smp=1 | 9/9 PASS | 16s | ✅ normal (code 0) |
| LA smp=8 | 9/9 PASS | 15s | ✅ normal (code 0) |
| RV smp=1 | 9/9 PASS | 15s | ✅ normal (code 0) |
| RV smp=8 | 9/9 PASS | 20s | ✅ normal (code 0) |

All runs: zero panics, zero SIGSEGV, zero SIGILL, zero fatal signals.

### Linux reference contract

`tests/mincore/mincore_contract.c` — no-libc raw syscall test covering:
mapped resident pages, unmapped ranges, NULL address, zero length, length
overflow, invalid vec pointer, unaligned address, partial ranges, read-only
mappings, mixed residency, and above-4GiB mappings. Builds for x86_64, RV64,
and LA64.  The working handoff reported Linux-reference coverage at 8/10, but
the raw reference transcript/hash is not included in `final-evidence.txt`;
retain that as an evidence gap for final regression rather than treating it as
an open CAgent blocker.

### Evidence

`~/oskernel-artifacts/mincore-fix-evidence-20260722/final-evidence.txt` on
cslab.  Full CAgent logs are under
`~/oskernel-artifacts/official-cagent-{la,rv}-20260722/`.

## Next steps (prioritized)

1. ~~**Verify TCP fix on cslab**~~ ✅ COMPLETED 2026-07-22
2. ~~**Fix sys_mincore with real page-table semantics**~~ ✅ COMPLETED 2026-07-22
3. ~~**Four-way runtime matrix**~~ ✅ COMPLETED 2026-07-22 — 36/36 PASS

4. ~~**Official CAgent**~~ ✅ COMPLETED 2026-07-22 — LA 10/10 in 33s and RV
   10/10 in 34s; both groups code 0 and both official judge outputs all-pass.

5. **BuildStorm functional G4 — ACTIVE**: First capture fresh, hash-linked
   official red baselines on LA and RV with the promoted kernels.  Reduce the
   first real failing operation, apply the smallest shared kernel fix, then
   require `BUILDSTORM_TOOLCHAIN ok`, `BUILDSTORM_MINIBUILD ok`,
   `BUILDSTORM_COMPILE ... ok=true ... arch=<a>`, and artifact size ≥500,000
   bytes on both architectures.  Do not optimize performance before G4.

6. **Cumulative regression and hygiene**: Rerun official CAgent, the 36/36
   matrix, affected dual-architecture gates, and a fresh hidden-filtered
   offline build.  Inventory/split the dirty worktree before proposing commits.

7. **Performance and delivery**: Only after BuildStorm functional green,
   capture identical-environment baselines and profile before optimization.
   Physical-board, licensing, packaging, and final full-suite gates remain open.

Do not commit, push, or submit to OJ without explicit authorization.
