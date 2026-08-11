# N1 — Socket Option and UDP Lifecycle Contract

Updated: 2026-07-19

## Purpose

Define the exact `setsockopt`/`getsockopt` and UDP bind/close/rebind behavior
the kernel must implement for iperf3 compatibility, based on the Linux kernel
ABI.  The current kernel candidate is **rejected** because it violates several
of these rules.

## Files

- `socket_options_test.c` — macOS/Linux host reference (uses Linux numeric
  constants; macOS output is diagnostic only because macOS SOL_SOCKET=0xffff).
- `guest_socket_test.c` — Guest-side deterministic red/green test (73 checks).
  Cross-compile for RV64/LA64, run inside QEMU guest.  Exits 0 only if every
  case passes.
- `linux_reference_transcript.log` — The same source built with
  `-Wall -Wextra -Werror -pedantic` and run in the network-disabled contest
  container: 73 passed, 0 failed, exit 0. SHA256:
  `aa5aa81621064fb2f7972fcddf204a38d0df450299fb8ddd1ac40c7e08ee1fb8`.

## Linux kernel ABI constants

```
SOL_SOCKET       =    1
IPPROTO_IP       =    0
IPPROTO_TCP      =    6
IPPROTO_UDP      =   17

SO_REUSEADDR     =    2
SO_ERROR         =    4
SO_SNDBUF        =    7
SO_RCVBUF        =    8

TCP_NODELAY      =    1
TCP_WINDOW_CLAMP =   10
TCP_CONGESTION   =   13

UDP_CORK         =    1
IP_TOS           =    1
```

## Socket option contract

### setsockopt

| Level | Optname | Expected behavior |
|-------|---------|-------------------|
| SOL_SOCKET (1) | SO_REUSEADDR (2) | Store value; return 0 |
| SOL_SOCKET (1) | SO_SNDBUF (7) | Accept; kernel adjusts internally; return 0 |
| SOL_SOCKET (1) | SO_RCVBUF (8) | Accept; kernel adjusts internally; return 0 |
| SOL_SOCKET (1) | Any other | **ENOPROTOOPT** |
| IPPROTO_TCP (6) | TCP_NODELAY (1) | Store value; return 0 |
| IPPROTO_TCP (6) | Any other | **ENOPROTOOPT** |
| IPPROTO_UDP (17) | UDP_CORK (1) | Store value; return 0 |
| IPPROTO_UDP (17) | Any other | **ENOPROTOOPT** |
| IPPROTO_IP (0) | IP_TOS (1) | Store value; return 0 |
| IPPROTO_IP (0) | Any other | **ENOPROTOOPT** |
| Any other level | Any | **ENOPROTOOPT** |

### getsockopt

| Level | Optname | Expected behavior |
|-------|---------|-------------------|
| SOL_SOCKET (1) | SO_REUSEADDR (2) | Return stored value (0 or 1); len=4 |
| SOL_SOCKET (1) | SO_SNDBUF (7) | Return kernel-adjusted buffer size; len=4 |
| SOL_SOCKET (1) | SO_RCVBUF (8) | Return kernel-adjusted buffer size; len=4 |
| SOL_SOCKET (1) | SO_ERROR (4) | Return 0 (no pending error); len=4 |
| SOL_SOCKET (1) | Any other | **ENOPROTOOPT** |
| IPPROTO_TCP (6) | TCP_NODELAY (1) | Return stored value (0 or 1); len=4 |
| IPPROTO_TCP (6) | Any other | **ENOPROTOOPT** |
| IPPROTO_UDP (17) | UDP_CORK (1) | Return stored value (0 or 1); len=4 |
| IPPROTO_UDP (17) | Any other | **ENOPROTOOPT** |
| IPPROTO_IP (0) | IP_TOS (1) | Return stored value; len=4 |
| IPPROTO_IP (0) | Any other | **ENOPROTOOPT** |
| Any other level | Any | **EOPNOTSUPP** |

**Critical rules:**

1. `setsockopt` with unknown level or unknown option within known level →
   `ENOPROTOOPT`.
2. `getsockopt` with unknown option within known level → `ENOPROTOOPT`.
3. `getsockopt` with completely unknown level → `EOPNOTSUPP` (not ENOPROTOOPT).
   This matches Linux kernel behavior: `sock_getsockopt` calls
   `sk->sk_prot->getsockopt` for non-SOL levels; if the protocol doesn't handle
   it, the generic path returns `EOPNOTSUPP`.

## UDP bind/close/rebind lifecycle contract

### Case 1: bind → close → rebind (same port)
- `bind(fd1, port=5001)` → 0
- `close(fd1)`
- `bind(fd2, port=5001)` → 0  (port freed by close)

### Case 2: double bind without SO_REUSEADDR
- `bind(fd1, port=5001)` → 0
- `bind(fd2, port=5001)` → **EADDRINUSE**

### Case 3: double bind with SO_REUSEADDR (same address:port)
- `setsockopt(fd1, SO_REUSEADDR, 1)` → 0
- `setsockopt(fd2, SO_REUSEADDR, 1)` → 0
- `bind(fd1, port=5001)` → 0
- `bind(fd2, port=5001)` → **0** (succeeds)
  Linux since 3.19 allows two UDP sockets with SO_REUSEADDR to bind the same
  address:port. For one unicast datagram, delivery is to one eligible socket;
  the reference test accepts either bound receiver and does not require a copy
  on both sockets.

### Case 4: close old → new survives (shared port, SO_REUSEADDR)
- Bind both fd1 and fd2 to same port with SO_REUSEADDR
- `close(fd1)` — old socket
- `sendto(fd2)` → must succeed (fd2 binding untouched)
- `getsockname(fd2)` → same port

### Case 5: close new → old survives (shared port, SO_REUSEADDR)
- Bind both fd1 and fd2 to same port with SO_REUSEADDR
- `close(fd2)` — new socket
- `sendto(fd1)` → must succeed (fd1 binding untouched)
- `getsockname(fd1)` → same port

### Case 6: sendto → recvfrom on shared port
- Bind both fd1 and fd2 to same port with SO_REUSEADDR
- `sendto(fd1, data)` to the shared port
- `recvfrom(fd1 or fd2)` → must receive the data

### Case 7: ephemeral port (port=0)
- `bind(fd, port=0)` → 0
- `getsockname(fd)` → non-zero port in range 20000-65535

### UDP loopback test
- Create receiver, bind to port
- Create sender, sendto receiver port
- `recvfrom(receiver)` → must receive the exact data sent

## Current kernel violations

### sys_setsockopt (kernel/kernel/src/syscall/socket.rs:421-461)

1. **Line 431-433:** `if level != SOL_SOCKET { return Ok(0); }`
   Violation: silently accepts non-SOL_SOCKET levels.  Must return
   `ENOPROTOOPT`.

2. **Line 455-458:** `_ => {}` (unknown SOL options)
   Violation: silently accepts unknown SOL_SOCKET options.  Must return
   `ENOPROTOOPT`.

### sys_getsockopt (kernel/kernel/src/syscall/socket.rs:463-510)

3. **Line 496-499:** `IPPROTO_IP | IPPROTO_TCP => { write 0 }`
   Violation: returns 0 for ALL IP/TCP options, even unknown ones.  Must
   return `ENOPROTOOPT` for unknown options, and the actual stored value for
   known ones.

4. **Line 500-503:** `IPPROTO_UDP => { write 0 }`
   Violation: returns 0 for ALL UDP options.  Must return `ENOPROTOOPT` for
   unknown options.

5. **Line 493:** `_ => return Err(Errno::EOPNOTSUPP)` (SOL_SOCKET unknown)
   Correct: returns `EOPNOTSUPP`.  (Note: the guest test expects ENOPROTOOPT
   here because that's what Linux returns for unknown SOL_SOCKET options.)

6. **Line 504-506:** `_ => return Err(Errno::EOPNOTSUPP)` (unknown level)
   Correct: returns `EOPNOTSUPP`.  Matches Linux behavior.

7. **SO_SNDBUF/SO_RCVBUF:** Hardcoded to return 32000.  Should track the
   value set by the user (or at minimum return a value >= what was set).

8. **sys_bind UDP with SO_REUSEADDR:** Returns `EALREADY` when
   UdpServer::bind fails.  Linux allows same address:port with SO_REUSEADDR
   for UDP; the kernel should permit this.

## iperf3 socket option calls

Based on the iperf3 source (esnet/iperf, `src/net.c`, `src/iperf_tcp.c`,
`src/iperf_udp.c`):

| level | optname | direction | value | on_error |
|-------|---------|-----------|-------|----------|
| SOL_SOCKET (1) | SO_REUSEADDR (2) | set | 1 | abort |
| SOL_SOCKET (1) | SO_SNDBUF (7) | set | 128K-16M | warn+continue |
| SOL_SOCKET (1) | SO_RCVBUF (8) | set | 128K-16M | warn+continue |
| SOL_SOCKET (1) | SO_SNDBUF (7) | get | — | silent |
| SOL_SOCKET (1) | SO_RCVBUF (8) | get | — | silent |
| SOL_SOCKET (1) | SO_ERROR (4) | get | — | warn |
| IPPROTO_IP (0) | IP_TOS (1) | set | 0x10 | warn+continue |
| IPPROTO_TCP (6) | TCP_NODELAY (1) | set | 1 | warn+continue |
| IPPROTO_TCP (6) | TCP_CONGESTION (13) | set | "cubic" | warn+continue |
| IPPROTO_TCP (6) | TCP_WINDOW_CLAMP (10) | set | window | warn+continue |
| IPPROTO_UDP (17) | UDP_CORK (1) | set | 0 or 1 | warn+continue |
| SOL_SOCKET (1) | SO_REUSEPORT (15) | set | 1 | warn+continue |

**Note:** The claim that "socket option handling is functionally sufficient for
iperf3" is an inference from error-handling tiers, not a verified fact from
running iperf3 under strace on the kernel.  The UDP failures could involve
socket option interactions not captured here.  The claim should be withdrawn
until verified with actual iperf3 strace output.

## Next steps

1. Preserve the completed Linux reference transcript (73/73).
2. Rerun the RV and LA binaries under QEMU 9.2.1, `-smp 8 -m 8G`, with normal
   shutdown. The current RV transcript is diagnostic only: QEMU 10.0.2,
   19 FAIL, 46 PASS, and host timeout 124; LA did not reach the guest test.
3. Fix socket option dispatch per this contract (N2).
4. Fix UDP lifecycle per this contract (N3).
5. Rerun `guest_socket_test.c` and require all 73 checks on both architectures.
6. Rerun iperf3 candidate-7 network image and measure improvement.
