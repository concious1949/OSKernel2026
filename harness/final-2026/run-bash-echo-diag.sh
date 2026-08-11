#!/usr/bin/env bash
#
# Focused diagnostic: #!/bin/bash → PT_INTERP → ld.so path.
#
# Creates a disposable copy of the official image, replaces the CAgent script
# with a minimal Bash-builtin-only echo, drops /.loader_trace, and runs it
# under QEMU 9.2.1.  The output is analysed for precise failure-point
# identification.
#
# Usage:
#   run-bash-echo-diag.sh rv|la
#
# Environment:
#   KERNEL               Path to kernel ELF (default: ./kernel-rv or ./kernel-la)
#   OFFICIAL_IMAGE       Path to official raw EXT4 image
#   QEMU_921_ROOT        QEMU 9.2.1 tree (default: /home/yxzhang/qemu-9.2.1-final-2026)
#   CONTEST_IMAGE        Docker image (default: zhouzhouyi/os-contest:20260510)
#   TIMEOUT_SECONDS      QEMU timeout (default: 60)
#   RUN_LOCAL            If set, run QEMU directly instead of via Docker
#   KEEP_IMAGE           If set, do not delete the diagnostic image on exit
#
# Output markers:
#   BASH_ECHO status=OK             — path/front-door marker only
#   [resolve_interpreter] FAIL      — PT_INTERP lookup failed (symlink/VFS issue)
#   dynamic interpreter not found:  — right before ENOENT return from exec
#   [dual-elf] main:                — dual-ELF main program loaded
#   [dual-elf] ldr:                 — loader (ld.so) parsed
#   can't add task ... ENOENT       — exec failed, kernel panicked
#   panic:                          — kernel panic
#
# The script EXITS NONZERO if any failure marker is detected or the expected
# success marker is absent.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"

ARCH="${1:-}"
case "$ARCH" in
    rv|la) ;;
    *)
        echo "usage: $0 rv|la" >&2
        exit 2
        ;;
esac

# --- Resolve paths ---
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-${ARCH}}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
EXPECTED_IMAGE_ID="sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-60}"

if [[ "$ARCH" == rv ]]; then
    QEMU_NAME="qemu-system-riscv64"
    DEFAULT_OFFICIAL_IMAGE="/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8/work/images/sdcard-rv-pub.img"
else
    QEMU_NAME="qemu-system-loongarch64"
    DEFAULT_OFFICIAL_IMAGE="/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8/work/images/sdcard-la-pub.img"
fi

OFFICIAL_IMAGE="${OFFICIAL_IMAGE:-$DEFAULT_OFFICIAL_IMAGE}"
QEMU_ROOT="${QEMU_921_ROOT:-/home/yxzhang/qemu-9.2.1-final-2026}"

# --- Validate inputs ---
[[ -f "$KERNEL" ]] || { echo "FAIL: kernel missing: $KERNEL" >&2; exit 1; }
[[ -f "$OFFICIAL_IMAGE" ]] || { echo "FAIL: official image missing: $OFFICIAL_IMAGE" >&2; exit 1; }
[[ -x "$QEMU_ROOT/bin/$QEMU_NAME" ]] || { echo "FAIL: QEMU missing: $QEMU_ROOT/bin/$QEMU_NAME" >&2; exit 1; }
[[ -f "${SCRIPT_DIR}/bash-echo-repro.sh" ]] || { echo "FAIL: repro script missing: ${SCRIPT_DIR}/bash-echo-repro.sh" >&2; exit 1; }

# --- Create disposable diagnostic image ---
STAGING="$(mktemp -d)"
cleanup() {
    if [[ "${KEEP_IMAGE:-0}" == "1" ]]; then
        echo "INFO: preserved diagnostic evidence: $STAGING"
    else
        rm -rf "$STAGING"
    fi
}
trap cleanup EXIT

DIAG_IMAGE="${STAGING}/diag-bash-echo-${ARCH}.img"
cp "$OFFICIAL_IMAGE" "$DIAG_IMAGE"
chmod u+w "$DIAG_IMAGE"  # official images are read-only
echo "INFO: diagnostic image: $DIAG_IMAGE ($(stat -c%s "$DIAG_IMAGE") bytes)"

# --- Build debugfs script ---
DEBUGFS_SCRIPT="${STAGING}/debugfs.cmds"
# Create empty file for /.loader_trace
: > "${STAGING}/.loader_trace"

cat > "$DEBUGFS_SCRIPT" <<'DEBUGFS_EOF'
DEBUGFS_EOF

# debugfs write needs an absolute host path; embed it.
# Do NOT rm first — overwrite the existing file so the inode stays valid.
# Do NOT use set_inode_field after write — it fails with
# "File not found by ext2_lookup" on ext4 images modified via debugfs -w.
echo "write ${STAGING}/.loader_trace /.loader_trace" >> "$DEBUGFS_SCRIPT"
echo "write ${SCRIPT_DIR}/bash-echo-repro.sh /glibc/cagent_testcode.sh" >> "$DEBUGFS_SCRIPT"

echo "INFO: debugfs commands:"
cat "$DEBUGFS_SCRIPT"

# --- Apply debugfs modifications ---
echo "--- debugfs output ---"
debugfs -w -f "$DEBUGFS_SCRIPT" "$DIAG_IMAGE" 2>&1 || {
    echo "FAIL: debugfs modification failed" >&2
    exit 1
}
echo "--- debugfs done ---"

# --- Repair filesystem after debugfs modifications ---
echo "--- e2fsck repair ---"
set +e
e2fsck -fy "$DIAG_IMAGE" 2>&1
fsck_status=$?
set -e
case "$fsck_status" in
    0|1) ;;
    *)
        echo "FAIL: e2fsck returned status $fsck_status" >&2
        exit 1
        ;;
esac
echo "--- e2fsck done ---"

# --- Verify modifications ---
echo "INFO: verifying image modifications..."
if ! debugfs -R 'stat /.loader_trace' "$DIAG_IMAGE" >/dev/null 2>&1; then
    echo "FAIL: /.loader_trace was not created" >&2
    exit 1
fi
if ! debugfs -R 'stat /glibc/cagent_testcode.sh' "$DIAG_IMAGE" >/dev/null 2>&1; then
    echo "FAIL: /glibc/cagent_testcode.sh was not created" >&2
    exit 1
fi
echo "INFO: image modifications verified"

# --- Run QEMU ---
QEMU_BIN="$QEMU_ROOT/bin/$QEMU_NAME"
echo "INFO: QEMU: $("$QEMU_BIN" --version | sed -n '1p')"

OUTPUT_FILE="${STAGING}/serial.log"

if [[ "${RUN_LOCAL:-0}" != "0" ]]; then
    # Run QEMU directly on the host (for cslab bare-metal)
    echo "INFO: running QEMU locally (RUN_LOCAL mode)"

    if [[ "$ARCH" == rv ]]; then
        qemu_args=(
            -L "$QEMU_ROOT/share/qemu"
            -machine virt
            -kernel "$KERNEL"
            -m 1G
            -nographic
            -smp 1
            -bios default
            -snapshot
            -drive "file=$DIAG_IMAGE,if=none,format=raw,id=x0"
            -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0
            -no-reboot
            -device virtio-net-device,netdev=net
            -netdev user,id=net
            -rtc base=utc
        )
    else
        qemu_args=(
            -L "$QEMU_ROOT/share/qemu"
            -kernel "$KERNEL"
            -m 1G
            -nographic
            -smp 1
            -snapshot
            -drive "file=$DIAG_IMAGE,if=none,format=raw,id=x0"
            -device virtio-blk-pci,drive=x0
            -no-reboot
            -device virtio-net-pci,netdev=net0
            -netdev user,id=net0
            -rtc base=utc
        )
    fi

    printf 'INFO: QEMU command:'
    printf ' %q' "$QEMU_BIN" "${qemu_args[@]}"
    printf '\n'
    set +e
    timeout "$TIMEOUT_SECONDS" "$QEMU_BIN" "${qemu_args[@]}" 2>&1 | tee "$OUTPUT_FILE"
    qemu_status=${PIPESTATUS[0]}
    set -e
else
    # Run via Docker container (official mode)
    echo "INFO: running QEMU via Docker container"

    actual_image_id="$(docker image inspect --format '{{.Id}}' "$CONTEST_IMAGE" 2>/dev/null || echo '')"
    if [[ -n "$actual_image_id" && "$actual_image_id" != "$EXPECTED_IMAGE_ID" ]]; then
        echo "WARN: contest image ID is $actual_image_id, expected $EXPECTED_IMAGE_ID" >&2
    fi

    container_script="$(cat <<'CONTEOF'
set -euo pipefail
qemu="/opt/qemu921/bin/$FINAL_QEMU_NAME"
"$qemu" --version | sed -n '1p'

if [[ "$FINAL_ARCH" == rv ]]; then
    qemu_args=(
        -L /opt/qemu921/share/qemu
        -machine virt
        -kernel /input/kernel
        -m 1G
        -nographic
        -smp 1
        -bios default
        -snapshot
        -drive file=/input/sdcard.img,if=none,format=raw,id=x0
        -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0
        -no-reboot
        -device virtio-net-device,netdev=net
        -netdev user,id=net
        -rtc base=utc
    )
else
    qemu_args=(
        -L /opt/qemu921/share/qemu
        -kernel /input/kernel
        -m 1G
        -nographic
        -smp 1
        -snapshot
        -drive file=/input/sdcard.img,if=none,format=raw,id=x0
        -device virtio-blk-pci,drive=x0
        -no-reboot
        -device virtio-net-pci,netdev=net0
        -netdev user,id=net0
        -rtc base=utc
    )
fi

timeout "$FINAL_TIMEOUT_SECONDS" "$qemu" "${qemu_args[@]}"
CONTEOF
    )"

    set +e
    docker run --rm \
        --network none \
        --user "$(id -u):$(id -g)" \
        -e "FINAL_ARCH=$ARCH" \
        -e "FINAL_QEMU_NAME=$QEMU_NAME" \
        -e "FINAL_TIMEOUT_SECONDS=$TIMEOUT_SECONDS" \
        -v "$KERNEL:/input/kernel:ro" \
        -v "$DIAG_IMAGE:/input/sdcard.img:ro" \
        -v "$QEMU_ROOT:/opt/qemu921:ro" \
        "$CONTEST_IMAGE" \
        bash -c "$container_script" 2>&1 | tee "$OUTPUT_FILE"
    qemu_status=${PIPESTATUS[0]}
    set -e
fi

# --- Analyse output ---
echo ""
echo "============ DIAGNOSTIC ANALYSIS ============"
echo "ARCH:           $ARCH"
echo "QEMU status:    $qemu_status"
echo "Kernel:         $(basename "$KERNEL")"
echo "Image SHA256:   $(sha256sum "$DIAG_IMAGE" | cut -d' ' -f1)"
echo "Serial SHA256:  $(sha256sum "$OUTPUT_FILE" | cut -d' ' -f1)"
echo ""

NORMALIZED="${STAGING}/serial-normalized.log"
tr -d '\r' < "$OUTPUT_FILE" > "$NORMALIZED"

# --- Decision tree ---
problems=0
if [[ "$qemu_status" -ne 0 ]]; then
    echo "  ❌ QEMU did not shut down normally (status $qemu_status)"
    problems=$((problems + 1))
fi

echo "--- Step 1: Shebang → /bin/bash ELF ---"
if grep -Fq '[exec] ELF path=/bin/bash' "$NORMALIZED"; then
    echo "  ✅ Kernel entered /bin/bash ELF loading"
else
    echo "  ❌ Kernel did NOT enter /bin/bash ELF path"
    if grep -Fq '[/bin/bash]' "$NORMALIZED"; then
        echo "     (found /bin/bash mention but no ELF load header)"
    fi
    if grep -Fq 'ENOENT' "$NORMALIZED"; then
        echo "     (ENOENT detected — likely script or /bin/bash open failed)"
    fi
    problems=$((problems + 1))
fi

echo ""
echo "--- Step 2: PT_INTERP resolution ---"
if grep -Fq '[exec] has_interp=true' "$NORMALIZED"; then
    echo "  ℹ️  /bin/bash has PT_INTERP (dynamic binary)"
else
    echo "  ℹ️  /bin/bash is static (no PT_INTERP) — unexpected"
fi

if grep -Fq '[resolve_interpreter] FAIL' "$NORMALIZED"; then
    echo "  ❌ PT_INTERP resolution FAILED"
    grep -F '[resolve_interpreter] FAIL' "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
    problems=$((problems + 1))
elif grep -Fq 'dynamic interpreter not found:' "$NORMALIZED"; then
    echo "  ❌ dynamic interpreter not found (ENOENT return)"
    grep -F 'dynamic interpreter not found:' "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
    problems=$((problems + 1))
elif grep -Fq 'loader-trace: interp' "$NORMALIZED"; then
    echo "  ✅ PT_INTERP resolution — loader-trace records:"
    grep -F 'loader-trace: interp' "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
else
    echo "  ⚠️  No interpreter resolution output found (could be pass or fail without diagnostic prints)"
fi

echo ""
echo "--- Step 3: Dual-ELF loading ---"
if grep -Fq '[dual-elf] main:' "$NORMALIZED"; then
    echo "  ✅ Dual-ELF main program mapped:"
    grep -F '[dual-elf] main:' "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
else
    echo "  ❌ Dual-ELF main setup did NOT start"
    problems=$((problems + 1))
fi

if grep -Fq '[dual-elf] ldr:' "$NORMALIZED"; then
    echo "  ✅ Dual-ELF loader (ld.so) parsed:"
    grep -F '[dual-elf] ldr:' "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
else
    echo "  ❌ Dual-ELF loader did NOT parse"
    problems=$((problems + 1))
fi

echo ""
echo "--- Step 4: Bash execution ---"
if grep -Fq 'BASH_ECHO status=OK' "$NORMALIZED"; then
    echo "  ✅ BASH_ECHO status=OK — path/front-door marker observed"
    echo "     This is not proof that multi-DSO Bash reached main()."
elif grep -Fq '#### OS COMP TEST GROUP START bash-echo-diag ####' "$NORMALIZED"; then
    echo "  ⚠️  Script START marker found but no BASH_ECHO OK"
    problems=$((problems + 1))
else
    echo "  ❌ Script did not execute — Bash/loader never reached main()"
    problems=$((problems + 1))
fi

echo ""
echo "--- Step 5: Kernel health ---"
if grep -Eq "panic|panicked" "$NORMALIZED"; then
    echo "  ❌ KERNEL PANIC detected:"
    grep -E "panic|panicked" "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
    problems=$((problems + 1))
else
    echo "  ✅ No kernel panic"
fi

if grep -Fq "can't add task" "$NORMALIZED"; then
    echo "  ❌ 'can't add task' exec failure detected:"
    grep -F "can't add task" "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
    problems=$((problems + 1))
fi

echo ""
echo "--- Full loader-trace (if enabled) ---"
if grep -Fq 'loader-trace:' "$NORMALIZED"; then
    echo "  loader-trace lines:"
    grep -F 'loader-trace:' "$NORMALIZED" | while read -r line; do
        echo "     $line"
    done
else
    echo "  (no loader-trace output — /.loader_trace may not have been read)"
fi

echo ""
echo "--- All [exec] headers ---"
grep -F '[exec]' "$NORMALIZED" | while read -r line; do
    echo "  $line"
done || echo "  (none)"

echo ""
echo "=============================================="

if [[ "$problems" -eq 0 ]]; then
    echo "VERDICT: PATH DIAGNOSTIC PASSED — not a Bash runtime or official-suite pass"
    exit 0
else
    echo "VERDICT: $problems problem(s) detected — see analysis above"
    exit 1
fi
