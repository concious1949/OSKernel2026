#!/usr/bin/env bash
#
# Dual-arch focused contract regression runner (phase-3 step 3).
#
# For each focused test (siginfo, futex-lost-wake, dma-bounce,
# signal-ppoll, wait4-chain, wait4-concurrent) x {rv, la}: builds a
# disposable image (journal-clear + debugfs injection of the testcode +
# binary into /glibc/buildstorm_testcode.sh), boots it with the pinned
# QEMU 9.2.1 contest shape (8 GiB, 8 vCPUs, -snapshot), and records
# serial.log + status + hashes. The host does not judge; it records
# evidence and prints the PASS/FAIL marker verdict.
#
# Usage:
#   KERNELS_ROOT=/path/to/kernels          (kernel-rv, kernel-la expected)
#   IMAGES_ROOT=/path/to/scratch-images    (disposable images, rw)
#   ARTIFACTS_ROOT=/path/to/evidence-root  (new run dirs created here)
#   [ARCHS="rv la" | "rv" | "la"]
#   [TESTS="siginfo futex-lost-wake dma-bounce signal-ppoll wait4-chain wait4-concurrent"]
#   [TIMEOUT_SECONDS=420]
#   ./run-focused-regression.sh
#
# Binaries: 2026OSImage-Pub/.local/builds/focused-binaries-20260809/
# Install scripts + testcode: harness/final-2026/install-*.debugfs and
# *-testcode*.sh. Run ONLY when no official QEMU run is in flight.

set -euo pipefail

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
HARNESS="$ROOT/harness/final-2026"
LOCAL="$ROOT/2026OSImage-Pub/.local"
ASSETS="$LOCAL/official-assets/b5ec6ef8"
QEMU_ROOT="${QEMU_ROOT:-$LOCAL/qemu-9.2.1}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
BINARIES="${BINARIES:-$LOCAL/builds/focused-binaries-20260809}"

KERNELS_ROOT="${KERNELS_ROOT:-$ROOT}"
IMAGES_ROOT="${IMAGES_ROOT:-$LOCAL/images}"
ARTIFACTS_ROOT="${ARTIFACTS_ROOT:-$LOCAL/logs/focused-regression-$(date -u +%Y%m%dT%H%M%SZ)}"
ARCHS="${ARCHS:-rv la}"
TESTS="${TESTS:-siginfo futex-lost-wake dma-bounce signal-ppoll wait4-chain wait4-concurrent}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-420}"

test -d "$ASSETS/work/images" || { echo "official images missing" >&2; exit 2; }
test -d "$BINARIES" || { echo "focused binaries missing: $BINARIES" >&2; exit 2; }
mkdir -p "$IMAGES_ROOT" "$ARTIFACTS_ROOT"

RV_SRC="$ASSETS/work/images/sdcard-rv-pub.img"
LA_SRC="$ASSETS/work/images/sdcard-la-pub.img"
RV_SHA_SRC="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"
LA_SHA_SRC="d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5"

sha256_ok() { test "$(sha256sum "$1" | cut -d ' ' -f 1)" = "$2"; }

run_one() {
    local arch="$1" test_name="$2"
    local img kernel qemu_name testcode install blkdev netdev bin_name
    # Binary base names follow the C sources; the siginfo install files are
    # the odd one out (install-siginfo-test{, -rv}.debugfs).
    case "$test_name" in
        siginfo)          bin_name="siginfo-test"          ; install_base="install-siginfo-test" ;;
        futex-lost-wake)  bin_name="futex-lost-wake-test"  ; install_base="install-futex-lost-wake" ;;
        dma-bounce)       bin_name="dma-bounce-test"       ; install_base="install-dma-bounce" ;;
        signal-ppoll)     bin_name="signal-ppoll-repro"    ; install_base="install-signal-ppoll" ;;
        wait4-chain)      bin_name="wait4-chain-test"      ; install_base="install-wait4-chain" ;;
        wait4-concurrent) bin_name="wait4-concurrent-test" ; install_base="install-wait4-concurrent" ;;
        *) echo "unknown test $test_name" >&2; return 1 ;;
    esac
    if test "$arch" = rv; then
        img="$IMAGES_ROOT/focused-$test_name-rv.img"
        kernel="$KERNELS_ROOT/kernel-rv"
        qemu_name=qemu-system-riscv64
        blkdev="-device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0"
        netdev="-device virtio-net-device,netdev=net"
        src_img="$RV_SRC"
    else
        img="$IMAGES_ROOT/focused-$test_name-la.img"
        kernel="$KERNELS_ROOT/kernel-la"
        qemu_name=qemu-system-loongarch64
        blkdev="-device virtio-blk-pci,drive=x0"
        netdev="-device virtio-net-pci,netdev=net"
        src_img="$LA_SRC"
    fi
    # install script suffix: rv -> -rv, la -> "" (LA files are the base names)
    if test "$arch" = rv; then
        install="$HARNESS/$install_base-rv.debugfs"
        testcode="$HARNESS/$test_name-testcode-rv.sh"
        binary="$BINARIES/$bin_name-rv"
    else
        install="$HARNESS/$install_base.debugfs"
        testcode="$HARNESS/$test_name-testcode.sh"
        binary="$BINARIES/$bin_name-la"
    fi
    test -f "$install" || { echo "skip $test_name/$arch: no $install" >&2; return 0; }
    test -f "$binary" || { echo "skip $test_name/$arch: no $binary" >&2; return 0; }
    test -f "$kernel" || { echo "skip $test_name/$arch: no kernel $kernel" >&2; return 0; }

    echo "== building disposable image $img"
    rm -f "$img"
    cp --reflink=auto "$src_img" "$img"
    # The official images ship with a pending journal that would revert
    # debugfs writes; clear it first (proven sequence).
    sg docker -c "docker run --rm --network none -v $img:/img.img:rw zhouzhouyi/os-contest:20260510 e2fsck -fy /img.img > /dev/null 2>&1" || true
    sg docker -c "docker run --rm --network none \
        -v $HARNESS:/workspace/harness/final-2026:ro \
        -v $BINARIES:/artifacts:ro \
        -v $img:/img.img:rw \
        zhouzhouyi/os-contest:20260510 \
        debugfs -w -f /workspace/harness/final-2026/$(basename "$install") /img.img > /dev/null 2>&1"

    artifact="$ARTIFACTS_ROOT/$test_name-$arch"
    test ! -e "$artifact"
    mkdir -p "$artifact"
    {
        printf 'run_kind=focused-regression\n'
        printf 'arch=%s\ntest=%s\n' "$arch" "$test_name"
        printf 'kernel=%s\ntest_image=%s\n' "$kernel" "$img"
        printf 'qemu_root=%s\ncontest_image=%s\n' "$QEMU_ROOT" "$CONTEST_IMAGE"
        printf 'timeout_seconds=%s\n' "$TIMEOUT_SECONDS"
        printf 'image_write_policy=read-only-mount-plus-qemu-snapshot\n'
    } > "$artifact/probe-metadata.txt"
    sha256sum "$kernel" > "$artifact/kernel.sha256"
    sha256sum "$img" > "$artifact/image.sha256"

    set +e
    sg docker -c "docker run --rm --network none --user \$(id -u):\$(id -g) \
        -e TRACE_TIMEOUT_SECONDS=$TIMEOUT_SECONDS \
        -e FINAL_ARCH=$arch \
        -v $kernel:/input/kernel:ro \
        -v $img:/input/sdcard.img:ro \
        -v $QEMU_ROOT:/opt/qemu921:ro \
        -v $artifact:/evidence \
        zhouzhouyi/os-contest:20260510 bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/$qemu_name
printf \"%s\n\" \"\$(\$qemu --version | sed -n 1p)\" > /evidence/qemu-version.txt
if test \"\$FINAL_ARCH\" = rv; then
    mach=\"-machine virt -bios default\"
    blkdev=\"-device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0\"
    netdev=\"-device virtio-net-device,netdev=net\"
else
    mach=\"\"
    blkdev=\"-device virtio-blk-pci,drive=x0\"
    netdev=\"-device virtio-net-pci,netdev=net\"
fi
set +e
timeout \"\$TRACE_TIMEOUT_SECONDS\" \$qemu \
    -L /opt/qemu921/share/qemu \
    \$mach \
    -kernel /input/kernel \
    -m 8G -nographic -smp 8 -snapshot \
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
    \$blkdev \
    -no-reboot \
    \$netdev \
    -netdev user,id=net \
    -rtc base=utc \
    2>&1 | tee /evidence/serial.log
qemu_status=\${PIPESTATUS[0]}
set -e
printf \"%s\n\" \"\$qemu_status\" > /evidence/qemu-status.txt
sha256sum /evidence/serial.log > /evidence/serial.log.sha256
'" 2>&1
    docker_status=$?
    set -e
    printf '%s\n' "$docker_status" > "$artifact/docker-status.txt"

    serial="$artifact/serial.log"
    # Marker verdict (host side, per test contract).
    local verdict="NO-MARKER"
    case "$test_name" in
        siginfo)           grep -q "SINFO status=OK" "$serial" && verdict="GREEN" || verdict="RED";;
        futex-lost-wake)   grep -q "FUTEXLW status=OK" "$serial" && verdict="GREEN" || verdict="RED";;
        dma-bounce)        grep -q "DMAWS status=OK" "$serial" && verdict="GREEN" || verdict="RED";;
        signal-ppoll)      grep -q "SIGPP status=OK" "$serial" && verdict="GREEN" || verdict="RED";;
        wait4-chain)       grep -q "W4T status=OK" "$serial" && verdict="GREEN" || verdict="RED";;
        wait4-concurrent)  grep -q "W4C status=OK" "$serial" && verdict="GREEN" || verdict="RED";;
    esac
    echo "RESULT $test_name/$arch: $verdict (qemu-status $(cat "$artifact/qemu-status.txt"))"
    printf '%s\n' "$verdict" > "$artifact/verdict.txt"
}

for arch in $ARCHS; do
    for t in $TESTS; do
        run_one "$arch" "$t"
    done
done
echo "Focused regression evidence: $ARTIFACTS_ROOT"
