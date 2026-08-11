# UDP Socket Candidate Audit — 2026-07-19

## Summary

The current UDP/socket candidate is implemented but rejected by fresh QEMU
9.2.1 verification.  The candidate's two hypotheses remain useful, but neither
the exact iperf socket option nor the required Linux port-reuse semantics has
been demonstrated by a focused test.  Do not treat this packet as a fix report.

## Root Cause Analysis

### Hypothesis 1: a protocol-level `getsockopt` is unsupported

**Observed symptom:** candidate 7 logged `getsockopt - Protocol not available`
near iperf activity.  The transcript does not identify the exact `level` and
`optname`, and the message also appears around TCP modes.

**Candidate change:** return zero for every IP/TCP/UDP protocol-level option.
This is broader than the evidence and is not established Linux behavior;
unsupported options normally require option-specific handling and may return
`ENOPROTOOPT`.

### Hypothesis 2: UDP port ownership is not released correctly

**Symptom:** When a UDP socket was closed and a new socket tried to bind to the
same port, the bind failed with `EADDRINUSE` even when `SO_REUSEADDR` was set.

**Candidate change:**
1. Added `so_reuseaddr` field to `SocketOptions` struct
2. Updated `sys_setsockopt` to store the `SO_REUSEADDR` value
3. Updated `sys_bind` to check `SO_REUSEADDR` before returning `EADDRINUSE`
4. Updated `sys_getsockopt` to return the actual stored `SO_REUSEADDR` value
5. Fixed `UdpServer::close` to correctly handle socket lifetime with
   `SO_REUSEADDR`

### Hypothesis 3: close ordering can remove another live binding

**Symptom:** When `SO_REUSEADDR` allowed a new socket to bind to the same port,
the old socket's `Drop` implementation could incorrectly remove the new socket's
binding.

**Root Cause:** The `UdpServer::close` function removed the port from the map
without checking if the socket being closed was the same as the one currently in
the map.

**Candidate change:** check pointer identity before removing the map entry.
This protects one close order, but replacing a live entry during bind remains
an unverified ownership model.

## Files Changed

### `kernel/kernel/src/socket.rs`
- Added `so_reuseaddr: bool` field to `SocketOptions` struct
- Updated all `SocketOptions` initializations to include `so_reuseaddr: false`
- Added `has_so_reuseaddr()` method to `Socket` struct
- Added `owns_binding` field to `Socket` to guard Drop behavior
- Updated `Socket::Drop` to only call `close()` when `owns_binding` is true,
  preventing reused sockets from destroying the listening socket's binding

### `kernel/kernel/src/syscall/socket.rs`
- Updated `sys_bind` to check `SO_REUSEADDR` before returning `EADDRINUSE`
- For UDP, delegated removal to `UdpServer::bind()` to avoid TOCTOU race
- Updated `sys_setsockopt` to actually store `SO_REUSEADDR` value
- Updated `sys_getsockopt` to:
  - Return actual `SO_REUSEADDR` value instead of hardcoded 32000
  - Handle `IPPROTO_UDP` level by returning 0 instead of `EOPNOTSUPP`
  - Handle `IPPROTO_IP` and `IPPROTO_TCP` levels by returning 0 instead of
    `ENOPROTOOPT`
  - Return 0 for `SO_ERROR` instead of `EPERM`

### `vendor/lose-net-stack-0.1.0/src/connection/mod.rs`
- Added `alloc_udp_port_locked()` helper for atomic bind operations

### `vendor/lose-net-stack-0.1.0/src/connection/udp.rs`
- Made `UdpServer::bind()` atomic: remove old entry + insert new entry under
  single `udp_map` lock hold, eliminating TOCTOU race with SO_REUSEADDR
- Updated `UdpServer::close` to check pointer equality before removing port

## Verification Status

- [x] Code changes implemented
- [x] Latest RV/LA ELF files and hashes located
- [ ] Focused red/green UDP test
- [x] RV QEMU 9.2.1 network regression run
- [x] Fresh RV/LA CAgent proxy matrix run
- [ ] Candidate accepted

## Fresh Evidence

- Candidate-7 RV network log:
  `82a590d28452b53617abe916d309d2e9fb41bf29d457d587ee041a88393e188a`.
  It recorded three iperf-glibc TCP successes, while UDP and the remaining
  network groups were red.
- Current RV network log:
  `8515def50c651a27eb8c214c52aa11d29e8a16ec5e8d0c05a0248630ae39860d`.
  It recorded 2 successes, 19 failures, one 180-second timeout, no panic, and
  QEMU exit zero.  All UDP cases remained red; reverse TCP regressed and
  iperf-musl timed out.
- Current CAgent proxy logs: RV
  `8fa7e1c039615d9f39bfd8362e4ede3237835776799b8376f126ce00e87c1450`
  in 31 seconds; LA
  `68ede4db4fc01efaa4f81326fe50ae6a3d1e786304f67a2915b4612126ff0dce`
  in 27 seconds.  These ten public scenarios do not exercise the UDP defect
  and are not official final-suite acceptance.

## Linux Comparison Required

Before another source change, record the exact Linux behavior for:

| Scenario | Required evidence |
|----------|-------------------|
| Observed iperf option | Exact `level`, `optname`, value, length, and errno |
| Unknown protocol option | Returned errno and output-buffer behavior |
| `SO_REUSEADDR` read/write | Stored value and invalid-length behavior |
| close then rebind | Success/failure and ownership transition |
| two live sockets, same port | Both bind orders and both close orders |
| ephemeral port | Allocation, close, and reuse |

## Impact on Candidate-7 Network Testing

The current candidate did not close either UDP failure and regressed one
previously successful TCP subcase.  Wrapper/QEMU exit zero is not a pass when
subcases fail or a group times out.

## Next Steps

1. Capture the exact iperf syscall contract and Linux reference output.
2. Add a deterministic source-built guest red test for options and lifetime.
3. Replace only behavior proved wrong by that test.
4. Run focused red/green, offline dual build, RV/LA network regression, then
   the CAgent proxy matrix.
5. Import and prioritize official final assets immediately when published.

SPDX-License-Identifier: CC-BY-SA-4.0
