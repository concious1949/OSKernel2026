# Network Tests

This directory contains the N1 socket contract analysis and test programs.

## Files

- `N1_SOCKET_CONTRACT.md` — Complete socket option + UDP lifecycle contract
  with every kernel violation documented.
- `socket_options_test.c` — Host reference program using Linux ABI constants.
  Compile and run on macOS (diagnostic) or Linux (reference).
- `guest_socket_test.c` — Guest-side deterministic red/green test.
  Cross-compile for RV64/LA64, run inside QEMU guest.
  Exits 0 only if all 73 checks pass; any failure → exit 1.
- `Makefile` — Cross-compilation for RV64 and LA64 (use on cslab).
- `linux_reference_transcript.log` — Pinned Linux reference: 73 PASS,
  0 FAIL, exit 0.
- `rv_red_transcript.log` — Diagnostic QEMU 10.0.2 red evidence; it is not
  dual-architecture QEMU 9.2.1 acceptance.

`guest_socket_test_rv` and `guest_socket_test_la` are generated build outputs.
Keep them in an isolated test artifact directory and do not commit or submit
them; the contest build must reproduce binaries from source.

## Quick start

### On macOS (diagnostic only):
```bash
gcc -o socket_options_test socket_options_test.c
./socket_options_test
```

### On cslab (contest container):
```bash
make rv la          # Cross-compile for both architectures
# Copy guest_socket_test_rv into the RV guest image
# Copy guest_socket_test_la into the LA guest image
# Run inside QEMU guest:
./guest_socket_test_rv   # expect FAIL on current kernel
./guest_socket_test_la   # expect FAIL on current kernel
```

## Expected behavior

### Current kernel (before N2/N3 fixes):
- Multiple FAIL cases in socket option dispatch
- UDP lifecycle cases may pass or fail with wrong errno

### After N2/N3 fixes:
- All 73 checks PASS
- Exit 0 on both architectures
