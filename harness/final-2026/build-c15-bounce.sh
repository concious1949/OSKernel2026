#!/usr/bin/env bash
#
# C15 step-3/4 build: the write-bounce fix kernels from the current dirty
# tree, in the pinned offline contest container.
#
#   make -B all                 -> feature-off RV + LA (kernel-rv, kernel-la)
#   make features=stallprobe ...-> stallprobe LA (for the v2 abort probe
#                                  rerun once the freeze is gone)
#
# Usage:
#   OUT_DIR=/path/to/new-build-dir ./build-c15-bounce.sh
#
# Exit 0 = both feature-off kernels built; hashes recorded.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
OUT_DIR="${OUT_DIR:?set OUT_DIR to a new build directory}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"

test ! -e "$OUT_DIR"
mkdir -p "$OUT_DIR"

# The container's /tmp shares the host disk; a full `cp -r /src` copies the
# multi-GB 2026OSImage-Pub/logs/images and exhausts it.  Copy only the
# build inputs (source tree minus the big non-source dirs).
# Anchored excludes: only the TOP-LEVEL dirs (tar patterns match any path
# component otherwise — `--exclude=tests` would also drop
# vendor/*/src/tests and break the vendor checksums).
COPY_SRC='mkdir -p /tmp/build && cd /src && tar cf - --exclude=./2026OSImage-Pub --exclude=./review_packets --exclude=./docs --exclude=./harness --exclude=./tests --exclude=./logs --exclude=./*.img . | (cd /tmp/build && tar xf -)'

echo "=== C15 bounce build (feature-off RV+LA) ==="
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$OUT_DIR:/out" \
    "$CONTEST_IMAGE" \
    bash -c "
        $COPY_SRC &&
        cd /tmp/build &&
        make -B all 2>&1 | tee /out/build.log
        echo '--- kernel hashes ---'
        sha256sum kernel-rv kernel-la
        sha256sum kernel-rv kernel-la > /out/kernel-hashes.txt
        file kernel-rv kernel-la > /out/kernel-file.txt
        cp kernel-rv kernel-la /out/
    "
echo "=== feature-off build done ==="
cat "$OUT_DIR/kernel-hashes.txt"

echo "=== stallprobe LA build (bounce + EXT4-GLOBAL owner probe) ==="
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$OUT_DIR:/out" \
    "$CONTEST_IMAGE" \
    bash -c "
        $COPY_SRC &&
        cd /tmp/build &&
        dd if=/dev/zero of=kernel/mount.img bs=1M count=16 2>/dev/null &&
        mkfs.ext4 -q -b 4096 -F -O ^metadata_csum_seed kernel/mount.img &&
        make -C kernel PLATFORM=loongarch64-qemu features=\"stallprobe ext4fs/stallprobe\" build 2>&1 | tee /out/build-stallprobe-la.log
        cp kernel/target/loongarch64-unknown-none/release/kernel /out/kernel-la-stallprobe
        sha256sum /out/kernel-la-stallprobe > /out/kernel-la-stallprobe.sha256
    "
cat "$OUT_DIR/kernel-la-stallprobe.sha256"

echo "=== stallprobe RV build (bounce + EXT4-GLOBAL owner probe) ==="
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$OUT_DIR:/out" \
    "$CONTEST_IMAGE" \
    bash -c "
        $COPY_SRC &&
        cd /tmp/build &&
        dd if=/dev/zero of=kernel/mount.img bs=1M count=16 2>/dev/null &&
        mkfs.ext4 -q -b 4096 -F -O ^metadata_csum_seed kernel/mount.img &&
        make -C kernel PLATFORM=riscv64-qemu features=\"stallprobe ext4fs/stallprobe\" build 2>&1 | tee /out/build-stallprobe-rv.log
        cp kernel/target/riscv64imac-unknown-none-elf/release/kernel /out/kernel-rv-stallprobe
        sha256sum /out/kernel-rv-stallprobe > /out/kernel-rv-stallprobe.sha256
    "
cat "$OUT_DIR/kernel-rv-stallprobe.sha256"
echo "Build artifacts in $OUT_DIR"
