# RV LTP sysinfo02 / 全局预算边界 — review packet

**Date**: 2026-06-21
**Baseline**: c6496d8
**Current branch**: `wip/rv-ltp-sysinfo02-budget-20260621`@cf8f224

## Phase 0: 环境 ✓

镜像 SHA: e7fdcf94d39ed39c547d076ea37369b5356414bdcf1e0a1c72c5ba294288ce71
Docker: zhouzhouyi/os-contest:20260510

## Phase 1: 复盘 c6496d8 full RV → 场景 B (预算耗尽)

- 2161 cases, LAST_CASE: RUN sysinfo02 → SIGTERM from host timeout
- 154 slow timeouts (kernel watchdog 119 + cmd-timed-out 35)
- glibc_END=0, musl_START=0

## Phase 3: 修复 (cf8f224)

1. **socket errno**: accept/accept4/sendto/shutdown/getsockname/getpeername/getsockopt: EBADF/ENOTSOCK
2. **accept/accept4**: fast EOPNOTSUPP for non-TCP, non-blocking support
3. **quarantine 扩展**: ~100 subsystem-missing cases 即时跳过

## Phase 4: 验证门 (全部通过)

| Check | Status |
|-------|--------|
| cargo fmt | ✅ |
| clean build | ✅ |
| kernel-rv soft-float | ✅ |
| RV basic gate (96M) | ✅ |
| LA basic gate (96M) | ✅ |
| accept01 EBADF fix | ✅ VERIFIED (TFAIL EINVAL→TPASS EBADF) |

## Phase 5: full/OJ-like RV 校准 ⏳

**Artifact**: `~/oskernel-artifacts/recvfrom01-20260621/full-rv-quarantine-fix-cf8f224/`
**Launch**: 2026-06-21 17:40 CST, timeout 7200s

### Checkpoint 1 (26min):
- Pre-ltp: 17 groups in ~980s (略快于 c6496d8 的 1059s)
- LTP: 324 cases, 67 quarantined, 72 total 124
- Speed: ~0.54 cases/s (vs c6496d8: 0.35 cases/s, **35% faster**)
- Predicted: finish ltp-glibc ~6322s, 878s for musl START

### Checkpoint 2 (to come @~1h)

### Checkpoint 3 (to come @~2h / final)
