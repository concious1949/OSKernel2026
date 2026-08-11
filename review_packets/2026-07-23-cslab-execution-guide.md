# CSLab Execution Guide — EXT4 Sparse Read Fix Verification

**Date:** 2026-07-23
**Status:** Superseded as a direct runbook; do not execute unchanged

> Audit note (2026-07-23 14:24 KST): the current `ext4.c` fails C compilation
> because of an extra closing brace at line 1803.  The active isolated cslab
> tree is `~/oskernel-final-2026-codex`, while commands below were drafted for
> `~/oskernel-final-2026`.  Step 1 also builds in container-local
> `/tmp/build`, so its later host-side copy commands do not identify the
> binaries produced by that build.  Follow the current queue in `PLAN.md`;
> retain the remainder of this file only as historical command design until a
> fresh source-hash → kernel-hash → transcript runbook is issued.

## Prerequisites

All source changes are in the synchronized worktree. On cslab:

```bash
cd ~/oskernel-final-2026
git diff --stat HEAD  # verify changes are synced
```

## Step 0: Record input state

```bash
RUN_ID="sparse-fix-$(date -u +%Y%m%dT%H%M%SZ)"
EVDIR="$HOME/oskernel-artifacts/$RUN_ID"
mkdir -p "$EVDIR"

cd ~/oskernel-final-2026
sha256sum vendor/lwext4_rust-0.2.0/c/lwext4/src/ext4.c > "$EVDIR/source-hashes.txt"
sha256sum kernel/filesystem/ext4fs/src/lib.rs >> "$EVDIR/source-hashes.txt"
git diff -- vendor/lwext4_rust-0.2.0/c/lwext4/src/ext4.c > "$EVDIR/ext4-sparse-fix.patch"
git diff -- kernel/filesystem/ext4fs/src/lib.rs >> "$EVDIR/ext4fs-readat-revert.patch"
echo "Source recorded."
```

## Step 1: Build kernels

```bash
docker run --rm --network=none \
    -v ~/oskernel-final-2026:/src:ro \
    -v "$EVDIR:/out" \
    zhouzhouyi/os-contest:20260510 \
    bash -c 'cp -r /src /tmp/build && cd /tmp/build && make -B all 2>&1' \
    | tee "$EVDIR/build.log"

# Copy kernels
cp ~/oskernel-final-2026/kernel-la "$EVDIR/"
cp ~/oskernel-final-2026/kernel-rv "$EVDIR/"
sha256sum "$EVDIR/kernel-la" "$EVDIR/kernel-rv" > "$EVDIR/kernel-hashes.txt"
file "$EVDIR/kernel-la" "$EVDIR/kernel-rv" > "$EVDIR/kernel-file.txt"
```

## Step 2: Cross-compile sparse test

```bash
docker run --rm --network=none \
    -v ~/oskernel-final-2026:/src:ro \
    -v "$EVDIR:/out" \
    zhouzhouyi/os-contest:20260510 \
    bash -c '
        loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror \
            -o /out/sparse_read_test_la /src/tests/ext4/sparse_read_test.c
        riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror \
            -o /out/sparse_read_test_rv /src/tests/ext4/sparse_read_test.c
        file /out/sparse_read_test_la /out/sparse_read_test_rv
    '
```

## Step 3: LA verification (primary target)

### 3a: Inject test into LA image

```bash
ASSET_ROOT="$HOME/oskernel-final-2026-official-assets/d69becb8"
LA_IMG="$ASSET_ROOT/work/images/sdcard-la-pub.img"
TEST_IMG="$EVDIR/la-test.img"

cp "$LA_IMG" "$TEST_IMG"

# Use debugfs to copy the test binary into the image
debugfs -w "$TEST_IMG" <<EOF
cd /tmp
write $EVDIR/sparse_read_test_la sparse_read_test
close
EOF

# Verify
debugfs -R "ls -l /tmp/sparse_read_test" "$TEST_IMG"
```

### 3b: Run sparse test on LA

```bash
QEMU="$HOME/qemu-9.2.1-final-2026/bin/qemu-system-loongarch64"
KERNEL="$EVDIR/kernel-la"

$QEMU -m 8G -smp 8 \
    -drive file="$TEST_IMG",format=raw,if=virtio \
    -kernel "$KERNEL" \
    -snapshot \
    -nographic \
    -serial file:"$EVDIR/la-sparse-test.serial" \
    -append "init=/tmp/sparse_read_test" \
    -monitor none
```

Check the serial log for "=== EXT4 Sparse Read Contract ===" and the pass/fail summary.

### 3c: Run rustup SHA256 check on LA

The LA rustup should now read correctly. Add a simple init script:

```bash
# Create a test script
cat > "$EVDIR/test-rustup.sh" <<'SCRIPT'
#!/bin/bash
echo "=== rustup sha256 ==="
sha256sum /root/.cargo/bin/rustup
echo "=== rustc version ==="
rustc --version
echo "=== cargo version ==="
cargo --version
echo "=== hello world ==="
cd /tmp
cargo new hello_world
cd hello_world
cargo build
./target/debug/hello_world
echo "=== uptime ==="
cut -d' ' -f1 /proc/uptime
echo "=== DONE ==="
SCRIPT

# Inject and run
debugfs -w "$TEST_IMG" <<EOF
cd /tmp
write $EVDIR/test-rustup.sh test_rustup.sh
close
EOF

$QEMU -m 8G -smp 8 \
    -drive file="$TEST_IMG",format=raw,if=virtio \
    -kernel "$KERNEL" \
    -snapshot -nographic \
    -serial file:"$EVDIR/la-rustup-check.serial" \
    -append "init=/bin/bash console=ttyS0" \
    -monitor none
```

### 3d: Run official BuildStorm on LA

```bash
OFFICIAL_SCRIPT="$ASSET_ROOT/source/scripts/buildstorm_testcode.sh"

# Copy official script into image
debugfs -w "$TEST_IMG" <<EOF
cd /
write $OFFICIAL_SCRIPT buildstorm_testcode.sh
close
EOF

# Run with official QEMU shape
$QEMU -m 8G -smp 8 \
    -drive file="$TEST_IMG",format=raw,if=virtio \
    -kernel "$KERNEL" \
    -snapshot -nographic \
    -serial file:"$EVDIR/la-buildstorm-official.serial" \
    -monitor none

# Run judge
python3 "$ASSET_ROOT/source/judge/judge_buildstorm-glibc.py" \
    "$EVDIR/la-buildstorm-official.serial" \
    > "$EVDIR/la-buildstorm-judge.json"
```

Expected markers:
- `BUILDSTORM_TOOLCHAIN ok`
- `BUILDSTORM_MINIBUILD ok`
- `BUILDSTORM_COMPILE mode=multi ok=true ... arch=loongarch64`

## Step 4: RV verification

Repeat Step 3 with RV kernel, QEMU, and image.

### 4a: RV Baseline (first)

This establishes the valid RV red baseline that was previously missing.

```bash
RV_IMG="$ASSET_ROOT/work/images/sdcard-rv-pub.img"
RV_QEMU="$HOME/qemu-9.2.1-final-2026/bin/qemu-system-riscv64"
RV_KERNEL="$EVDIR/kernel-rv"

$RV_QEMU -m 8G -smp 8 \
    -drive file="$RV_IMG",format=raw,if=virtio \
    -kernel "$RV_KERNEL" \
    -snapshot -nographic \
    -serial file:"$EVDIR/rv-buildstorm-official.serial" \
    -monitor none

python3 "$ASSET_ROOT/source/judge/judge_buildstorm-glibc.py" \
    "$EVDIR/rv-buildstorm-official.serial" \
    > "$EVDIR/rv-buildstorm-judge.json"
```

### 4b: RV focused verification

Same as Step 3 but with RV binaries and QEMU.

## Step 5: Cumulative regression (after G4 green)

```bash
# Run runtime matrix
cd ~/oskernel-final-2026/harness/final-2026

# CAgent LA
KERNEL="$EVDIR/kernel-la" IMAGE="$LA_IMG" ./run-cagent-smoke-la.sh

# CAgent RV
KERNEL="$EVDIR/kernel-rv" IMAGE="$RV_IMG" ./run-cagent-smoke-rv.sh

# Runtime matrix
KERNEL_LA="$EVDIR/kernel-la" KERNEL_RV="$EVDIR/kernel-rv" ./runtime-matrix.sh

# Hidden-filtered build
cd ~/oskernel-final-2026
# Export without hidden files and rebuild
```

## Acceptance Gates

| Gate | Check |
|------|-------|
| LA sparse test | All checks PASS |
| LA rustup SHA256 | `09c3b7b029daeb4a51a2a39fc2330344baa11da71763b66ea72c0cae12a44240` |
| LA rustc --version | exits 0 with version string |
| LA cargo --version | exits 0 with version string |
| LA cargo build hello | exits 0, binary runs |
| LA uptime cut | works |
| LA BUILDSTORM_TOOLCHAIN | ok |
| LA BUILDSTORM_MINIBUILD | ok |
| LA BUILDSTORM_COMPILE | ok=true, bytes>=500000 |
| LA judge | 4/4 |
| RV BUILDSTORM_TOOLCHAIN | ok |
| RV BUILDSTORM_MINIBUILD | ok |
| RV BUILDSTORM_COMPILE | ok=true, bytes>=500000 |
| RV judge | 4/4 |
| CAgent LA | 10/10 |
| CAgent RV | 10/10 |
| 36/36 matrix | all PASS |
| make all | clean hidden-filtered build |
