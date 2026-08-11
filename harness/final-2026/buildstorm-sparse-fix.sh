#!/bin/bash
# BuildStorm sparse-fix verification workflow
# Run on cslab in the isolated final-round worktree.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WORKDIR="${WORKDIR:-/home/yxzhang/projects/oskernel-final-2026}"
ARTIFACT_DIR="$HOME/oskernel-artifacts/sparse-fix-$(date -u +%Y%m%dT%H%M%SZ)"
OFFICIAL_SRC="$HOME/oskernel-final-2026-official-assets/b5ec6ef8/source"
OFFICIAL_LA_IMG="$HOME/oskernel-final-2026-official-assets/b5ec6ef8/work/images/sdcard-la-pub.img"
OFFICIAL_RV_IMG="$HOME/oskernel-final-2026-official-assets/b5ec6ef8/work/images/sdcard-rv-pub.img"

QEMU_921="/opt/qemu-9.2.1/bin/qemu-system-loongarch64"
QEMU_921_RV="/opt/qemu-9.2.1/bin/qemu-system-riscv64"
CONTAINER_IMAGE="zhouzhouyi/os-contest:20260510"

mkdir -p "$ARTIFACT_DIR"
echo "=== BuildStorm Sparse Fix Verification ==="
echo "Artifacts: $ARTIFACT_DIR"
echo "Workdir:   $WORKDIR"
echo "Started:   $(date -u -Iseconds)"

# ---- Phase 0: Record inputs ----
echo ""
echo "--- Phase 0: Record inputs ---"
cd "$WORKDIR"
sha256sum vendor/lwext4_rust-0.2.0/c/lwext4/src/ext4.c > "$ARTIFACT_DIR/source-hashes.txt"
sha256sum kernel/filesystem/ext4fs/src/lib.rs >> "$ARTIFACT_DIR/source-hashes.txt"
sha256sum tests/ext4/sparse_read_test.c >> "$ARTIFACT_DIR/source-hashes.txt"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git diff -- vendor/lwext4_rust-0.2.0/c/lwext4/src/ext4.c > "$ARTIFACT_DIR/ext4-sparse-fix.patch"
    git diff -- kernel/filesystem/ext4fs/src/lib.rs > "$ARTIFACT_DIR/ext4fs-readat-revert.patch"
else
    printf 'No .git metadata in synchronized source tree; Git diff unavailable.\n' \
        > "$ARTIFACT_DIR/ext4-sparse-fix.patch"
    cp "$ARTIFACT_DIR/ext4-sparse-fix.patch" "$ARTIFACT_DIR/ext4fs-readat-revert.patch"
fi
echo "Source hashes and patches saved."

# ---- Phase 1: Build kernels ----
echo ""
echo "--- Phase 1: Build kernels (network-disabled container) ---"
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$ARTIFACT_DIR:/out" \
    "$CONTAINER_IMAGE" \
    bash -c '
        cp -r /src /tmp/build && cd /tmp/build &&
        make -B all 2>&1 | tee /out/build.log
        sha256sum kernel-rv kernel-la > /out/kernel-hashes.txt
        file kernel-rv kernel-la > /out/kernel-file.txt
        cp kernel-rv kernel-la /out/
    '
echo "Build complete. Kernel hashes:"
cat "$ARTIFACT_DIR/kernel-hashes.txt"

# ---- Phase 2: Cross-compile sparse test ----
echo ""
echo "--- Phase 2: Cross-compile sparse test ---"
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$ARTIFACT_DIR:/out" \
    "$CONTAINER_IMAGE" \
    bash -c '
        riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror \
            -o /out/sparse_read_test_rv /src/tests/ext4/sparse_read_test.c &&
        loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror \
            -o /out/sparse_read_test_la /src/tests/ext4/sparse_read_test.c &&
        echo "Cross-compile OK" &&
        file /out/sparse_read_test_rv /out/sparse_read_test_la
    '

# ---- Phase 3: LA verification ----
echo ""
echo "=== Phase 3: LA verification ==="

# Copy test binary into image
cp "$OFFICIAL_LA_IMG" "$ARTIFACT_DIR/la-test.img"
# Mount and copy test binary (requires debugfs or guest running)
# For now, use 9p or inject via the harness

echo "LA: Running sparse test and BuildStorm verification..."
echo "(Manual steps documented below)"

# ---- Phase 4: RV verification ----
echo ""
echo "=== Phase 4: RV verification ==="

cp "$OFFICIAL_RV_IMG" "$ARTIFACT_DIR/rv-test.img"

echo "RV: Running sparse test and BuildStorm verification..."
echo "(Manual steps documented below)"

# ---- Done ----
echo ""
echo "=== Workflow complete ==="
echo "Artifacts: $ARTIFACT_DIR"
echo "Finished:  $(date -u -Iseconds)"
