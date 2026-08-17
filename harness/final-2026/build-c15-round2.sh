#!/usr/bin/env bash
#
# C15 round-2 build (2026-08-17): the reworked probes from the current
# dirty tree, in the pinned offline contest container.
#
#   make -B all                     -> feature-off RV + LA (must equal the
#                                      round-1 hashes 2a26af52… / 1a11f893…)
#   make features=stallprobe … LA   -> extended write-err probe kernel
#                                      (pid/tid/fd/errno/ft/flags/offset/
#                                      path + fd aliases; safe freeze probe)
#   make features=stallprobe execslotdiag … RV -> the OJ-shape diagnostic
#                                      combo (freeze probe + EXEC-SLOT
#                                      trap/miss lines + current_task()
#                                      caller reporting + EXT4 owner probe)
#
# Usage:
#   OUT_DIR=/path/to/new-build-dir ./build-c15-round2.sh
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
# 2026-08-17: `./kernel/target` MUST be excluded — it is 3.9 GB of HOST
# cache (rlibs from 09:15Z builds); copying it in lets cargo reuse stale
# rlibs where fingerprints match, producing hybrid binaries that break
# feature-off byte-identity checks (2026-08-17 round-2 contamination).
COPY_SRC='mkdir -p /tmp/build && cd /src && tar cf - --exclude=./2026OSImage-Pub --exclude=./review_packets --exclude=./docs --exclude=./harness --exclude=./tests --exclude=./logs --exclude=./*.img --exclude=./kernel/target . | (cd /tmp/build && tar xf -)'

echo "=== round-2 feature-off build (RV+LA) ==="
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

echo "=== LA diagnostic build (stallprobe + ext4fs/stallprobe) ==="
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$OUT_DIR:/out" \
    "$CONTEST_IMAGE" \
    bash -c "
        $COPY_SRC &&
        cd /tmp/build &&
        dd if=/dev/zero of=kernel/mount.img bs=1M count=16 2>/dev/null &&
        mkfs.ext4 -q -b 4096 -F -O ^metadata_csum_seed kernel/mount.img &&
        make -C kernel PLATFORM=loongarch64-qemu features=\"stallprobe ext4fs/stallprobe\" build 2>&1 | tee /out/build-la-diag.log
        cp kernel/target/loongarch64-unknown-none/release/kernel /out/kernel-la-diag
        sha256sum /out/kernel-la-diag > /out/kernel-la-diag.sha256
    "
cat "$OUT_DIR/kernel-la-diag.sha256"

echo "=== RV diagnostic combo build (stallprobe + execslotdiag + ext4fs/stallprobe) ==="
docker run --rm --network=none \
    -v "$WORKDIR:/src:ro" \
    -v "$OUT_DIR:/out" \
    "$CONTEST_IMAGE" \
    bash -c "
        $COPY_SRC &&
        cd /tmp/build &&
        dd if=/dev/zero of=kernel/mount.img bs=1M count=16 2>/dev/null &&
        mkfs.ext4 -q -b 4096 -F -O ^metadata_csum_seed kernel/mount.img &&
        make -C kernel PLATFORM=riscv64-qemu features=\"stallprobe execslotdiag ext4fs/stallprobe\" build 2>&1 | tee /out/build-rv-diag.log
        cp kernel/target/riscv64imac-unknown-none-elf/release/kernel /out/kernel-rv-diag
        sha256sum /out/kernel-rv-diag > /out/kernel-rv-diag.sha256
    "
cat "$OUT_DIR/kernel-rv-diag.sha256"
echo "Build artifacts in $OUT_DIR"
