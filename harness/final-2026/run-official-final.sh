#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
VALIDATOR="$SCRIPT_DIR/validate-buildstorm-evidence.py"

OFFICIAL_HEAD="b5ec6ef8497e1818cbdec3b54bb722f036e57972"
OFFICIAL_TREE="48bf203392eff13d85e7ad51674be4e615c4c2f1"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
# Docker 29's containerd image store reports the manifest digest as .Id;
# the classic store reported the config digest. Accept either pinned form.
EXPECTED_IMAGE_MANIFEST="sha256:8d501be54f4d8391d53037ef4d0dba7463115d1ea796c8f157d5d07a87af8d58"
EXPECTED_IMAGE_CONFIG="sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac"
DEFAULT_ASSET_ROOT="/data/users/yxzhang/projects/oskernel-final-2026/2026OSImage-Pub/.local/official-assets/b5ec6ef8"
DEFAULT_QEMU_ROOT="/data/users/yxzhang/projects/oskernel-final-2026/2026OSImage-Pub/.local/qemu-9.2.1"
RV_IMAGE_SHA256="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"
LA_IMAGE_SHA256="d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5"
RV_ARCHIVE_SHA256="cba87f43ae569bcf2b8e4614f75cec1bf51bedb2804626fe466fcce3861df6f1"
LA_ARCHIVE_SHA256="2c411447274fbd83505d2fac505a5d9e8ed8ff3bdfc3d2d6cbdb8f61ff7d90d2"
RV_TG_XTASK_SHA256="83a258aaf650a53af87c3755ec2dda55789c5320d9809ef8463878ab2a51b063"
LA_TG_XTASK_SHA256="bbb78e8c453224c2966714f2bfbc412da9dd814d7121da7b539cb75b1cca0140"
RV_QEMU_SHA256="bd581e3b0ff247d36c6d2cc36b60d677f1d8833188ef248cf77f04d2e4ad21d9"
LA_QEMU_SHA256="6715f6cea3aead8373ed957cbc016ecf4a3b355e1d9d8cb80a6dc4bfc4347d9c"
PLATFORM_TIMEOUT_SECONDS=3000

ARCH="${1:-${ARCH:-}}"
ASSET_ROOT="${OFFICIAL_ASSET_ROOT:-$DEFAULT_ASSET_ROOT}"
QEMU_ROOT="${QEMU_921_ROOT:-$DEFAULT_QEMU_ROOT}"
SOURCE_DIR="$ASSET_ROOT/source"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-$PLATFORM_TIMEOUT_SECONDS}"

usage() {
    cat <<'EOF'
Usage: run-official-final.sh rv|la

Runs the unmodified official final image with the pinned contest container,
QEMU 9.2.1, 8 GiB RAM, 8 vCPUs, and -snapshot. The run directory contains the
serial log, QEMU status, command metadata, and both official judge outputs.
Until current-share-attested.txt proves current-share byte parity and records
the provenance, the known official bytes are recorded as provisional.

Environment:
  KERNEL               Kernel ELF (default: ./kernel-rv or ./kernel-la).
  TEST_IMAGE            Raw official image under work/images by default.
                       A different image requires ALLOW_DIAGNOSTIC_IMAGE=1
                       and is recorded as diagnostic, never official.
  LOG_ROOT              Evidence parent under OFFICIAL_ASSET_ROOT/logs.
  RUN_ID                New evidence directory name; must not already exist.
  OFFICIAL_ASSET_ROOT   Pinned official asset root on cslab.
  QEMU_921_ROOT         Source-verified QEMU 9.2.1 runner root.
  TIMEOUT_SECONDS       Host timeout, default 3000 (official platform total).
                       A different value requires ALLOW_DIAGNOSTIC_TIMEOUT=1
                       and is recorded as diagnostic, never official.
  CONTEST_IMAGE         Contest container tag; its immutable ID is checked.
  OJ_MEM                Guest memory, default 8G (OJ shape: rv 16G / la 36G).
  OJ_SMP                Guest vCPUs, default 8 (OJ shape: rv 8 / la 12).
  OJ_SNAPSHOT           1 (default) = -snapshot; 0 = real OJ shape (no
                        -snapshot).  A non-default OJ shape is recorded in
                        the probe metadata as diagnostic-shape, never
                        official-acceptance.
EOF
}

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

case "$ARCH" in
    rv)
        default_kernel="$PWD/kernel-rv"
        default_image="$ASSET_ROOT/work/images/sdcard-rv-pub.img"
        expected_image_sha="$RV_IMAGE_SHA256"
        qemu_name="qemu-system-riscv64"
        expected_qemu_sha="$RV_QEMU_SHA256"
        ;;
    la)
        default_kernel="$PWD/kernel-la"
        default_image="$ASSET_ROOT/work/images/sdcard-la-pub.img"
        expected_image_sha="$LA_IMAGE_SHA256"
        qemu_name="qemu-system-loongarch64"
        expected_qemu_sha="$LA_QEMU_SHA256"
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

KERNEL="${KERNEL:-$default_kernel}"
TEST_IMAGE="${TEST_IMAGE:-$default_image}"
LOG_ROOT="${LOG_ROOT:-$ASSET_ROOT/logs}"
RUN_ID="${RUN_ID:-final-$ARCH-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_KIND=official
timeout_is_diagnostic=0

case "$RUN_ID" in
    ""|.|..|*/*)
        fail "RUN_ID must be a single non-empty directory name"
        ;;
esac
case "$TIMEOUT_SECONDS" in
    ""|0|*[!0-9]*)
        fail "TIMEOUT_SECONDS must be a positive integer"
        ;;
esac
if test "$TIMEOUT_SECONDS" != "$PLATFORM_TIMEOUT_SECONDS"; then
    test "${ALLOW_DIAGNOSTIC_TIMEOUT:-0}" = 1 ||
        fail "custom timeout requires ALLOW_DIAGNOSTIC_TIMEOUT=1"
    timeout_is_diagnostic=1
fi
case "$LOG_ROOT" in
    "$ASSET_ROOT/logs"|"$ASSET_ROOT/logs/"*)
        ;;
    *)
        fail "LOG_ROOT must remain under $ASSET_ROOT/logs"
        ;;
esac
case "$LOG_ROOT" in
    *'/../'*|*/..|../*|..|*'/./'*|*/.)
        fail "LOG_ROOT must not contain traversal components"
        ;;
esac
test -d "$ASSET_ROOT" || fail "asset root is not a directory: $ASSET_ROOT"
test -d "$ASSET_ROOT/logs" ||
    fail "asset log root is not a directory: $ASSET_ROOT/logs"
test -d "$LOG_ROOT" || fail "LOG_ROOT must be an existing directory: $LOG_ROOT"
asset_root_real="$(realpath "$ASSET_ROOT")" || fail "cannot resolve asset root"
asset_logs_real="$(realpath "$ASSET_ROOT/logs")" ||
    fail "cannot resolve asset log root"
test "$asset_logs_real" = "$asset_root_real/logs" ||
    fail "ASSET_ROOT/logs must not be a symlink"
log_root_real="$(realpath "$LOG_ROOT")" || fail "cannot resolve LOG_ROOT"
case "$log_root_real" in
    "$asset_logs_real"|"$asset_logs_real/"*)
        ;;
    *)
        fail "LOG_ROOT must resolve under $ASSET_ROOT/logs"
        ;;
esac
LOG_ROOT="$log_root_real"
RUN_DIR="$LOG_ROOT/$RUN_ID"

if test "$ASSET_ROOT" != "$DEFAULT_ASSET_ROOT" ||
    test "$TEST_IMAGE" != "$default_image"; then
    test "${ALLOW_DIAGNOSTIC_IMAGE:-0}" = 1 ||
        fail "custom asset root/image requires ALLOW_DIAGNOSTIC_IMAGE=1"
    RUN_KIND=diagnostic
fi

test -f "$KERNEL" || fail "kernel missing: $KERNEL"
test -f "$TEST_IMAGE" || fail "official raw image missing: $TEST_IMAGE"
test -x "$VALIDATOR" || fail "BuildStorm evidence validator missing or not executable: $VALIDATOR"
kernel_sha="$(sha256sum "$KERNEL" | cut -d ' ' -f 1)"
image_sha="$(sha256sum "$TEST_IMAGE" | cut -d ' ' -f 1)"
share_attestation_sha=unavailable
if test "$RUN_KIND" != diagnostic; then
    test "$image_sha" = "$expected_image_sha" ||
        fail "raw image SHA256 is $image_sha, expected $expected_image_sha"

    verified_manifest="$ASSET_ROOT/manifests/known-assets-verified.txt"
    test -f "$verified_manifest" ||
        fail "known-byte manifest missing: $verified_manifest"
    grep -Fq "$image_sha  $TEST_IMAGE" "$verified_manifest" ||
        fail "raw image SHA256 is not present in $verified_manifest"

    share_attestation="$ASSET_ROOT/manifests/current-share-attested.txt"
    if test -f "$share_attestation"; then
        grep -Fxq 'attestation_status=current-share-byte-parity-confirmed' \
            "$share_attestation" || fail "current-share attestation has no pass status"
        grep -Fxq "source_head=$OFFICIAL_HEAD" "$share_attestation" ||
            fail "current-share attestation source pin mismatch"
        grep -Fxq "source_tree=$OFFICIAL_TREE" \
            "$share_attestation" || fail "current-share attestation tree mismatch"
        grep -Fxq 'evidence_method=user-provided-current-share-download-sha256' \
            "$share_attestation" || fail "current-share attestation method mismatch"
        grep -Fxq \
            'share_url=https://pan.baidu.com/s/1zTb2NPCp9HE_l_M-3-oczg?pwd=kyva' \
            "$share_attestation" || fail "current-share attestation URL mismatch"
        grep -Fxq 'share_folder=2026OSImage-Pub' "$share_attestation" ||
            fail "current-share attestation folder mismatch"
        grep -Fxq \
            'share_observation_source=public-share-browser-listing-plus-user-provided-download' \
            "$share_attestation" || fail "current-share observation source mismatch"
        grep -Fxq \
            'raw_hash_basis=verified-cslab-decompression-of-byte-identical-archive' \
            "$share_attestation" || fail "current-share raw hash basis mismatch"
        grep -Fxq 'rv_filename=sdcard-rv-pub.img.gz' "$share_attestation" ||
            fail "current-share attestation RV filename mismatch"
        grep -Fxq 'la_filename=sdcard-la-pub.img.gz' "$share_attestation" ||
            fail "current-share attestation LA filename mismatch"
        grep -Fxq 'rv_size=2138539618' "$share_attestation" ||
            fail "current-share attestation RV size mismatch"
        grep -Fxq 'la_size=2156749715' "$share_attestation" ||
            fail "current-share attestation LA size mismatch"
        grep -Fxq 'rv_fs_id=unavailable' "$share_attestation" ||
            fail "current-share attestation RV fs_id mismatch"
        grep -Fxq 'la_fs_id=unavailable' "$share_attestation" ||
            fail "current-share attestation LA fs_id mismatch"
        grep -Fxq "rv_archive_sha256=$RV_ARCHIVE_SHA256" "$share_attestation" ||
            fail "current-share attestation RV archive hash mismatch"
        grep -Fxq "la_archive_sha256=$LA_ARCHIVE_SHA256" "$share_attestation" ||
            fail "current-share attestation LA archive hash mismatch"
        grep -Fxq "rv_raw_sha256=$RV_IMAGE_SHA256" "$share_attestation" ||
            fail "current-share attestation RV raw hash mismatch"
        grep -Fxq "la_raw_sha256=$LA_IMAGE_SHA256" "$share_attestation" ||
            fail "current-share attestation LA raw hash mismatch"
        grep -Fxq 'rv_tg_xtask_size=277827240' "$share_attestation" ||
            fail "current-share attestation RV tg-xtask size mismatch"
        grep -Fxq 'la_tg_xtask_size=280919472' "$share_attestation" ||
            fail "current-share attestation LA tg-xtask size mismatch"
        grep -Fxq "rv_tg_xtask_sha256=$RV_TG_XTASK_SHA256" \
            "$share_attestation" ||
            fail "current-share attestation RV tg-xtask hash mismatch"
        grep -Fxq "la_tg_xtask_sha256=$LA_TG_XTASK_SHA256" \
            "$share_attestation" ||
            fail "current-share attestation LA tg-xtask hash mismatch"
        share_attestation_sha="$(sha256sum "$share_attestation" | cut -d ' ' -f 1)"
    else
        RUN_KIND=provisional
    fi
fi
if test "$timeout_is_diagnostic" = 1; then
    RUN_KIND=diagnostic
fi

echo "ASSET_CLASSIFICATION: $RUN_KIND"

test -x "$QEMU_ROOT/bin/$qemu_name" ||
    fail "QEMU 9.2.1 executable missing: $QEMU_ROOT/bin/$qemu_name"
test -d "$QEMU_ROOT/share/qemu" ||
    fail "QEMU 9.2.1 firmware directory missing: $QEMU_ROOT/share/qemu"
qemu_sha="$(sha256sum "$QEMU_ROOT/bin/$qemu_name" | cut -d ' ' -f 1)"
test "$qemu_sha" = "$expected_qemu_sha" ||
    fail "QEMU $qemu_name SHA256 is $qemu_sha, expected $expected_qemu_sha"
test -d "$SOURCE_DIR/.git" || fail "official source clone missing: $SOURCE_DIR"
test "$(git -C "$SOURCE_DIR" rev-parse HEAD)" = "$OFFICIAL_HEAD" ||
    fail "official source HEAD does not match $OFFICIAL_HEAD"
test "$(git -C "$SOURCE_DIR" rev-parse 'HEAD^{tree}')" = "$OFFICIAL_TREE" ||
    fail "official source tree does not match $OFFICIAL_TREE"
test -z "$(git -C "$SOURCE_DIR" status --porcelain)" ||
    fail "official source clone is not clean"

actual_image_id="$(docker image inspect --format '{{.Id}}' "$CONTEST_IMAGE" 2>/dev/null ||
    fail "cannot inspect contest image $CONTEST_IMAGE (is it loaded in this docker?)")"
case "$actual_image_id" in
    "$EXPECTED_IMAGE_MANIFEST"|"$EXPECTED_IMAGE_CONFIG")
        ;;
    *)
        fail "contest image ID is $actual_image_id; expected manifest $EXPECTED_IMAGE_MANIFEST or config $EXPECTED_IMAGE_CONFIG"
        ;;
esac
test ! -e "$RUN_DIR" || fail "evidence directory already exists: $RUN_DIR"
install -d -m 0755 "$RUN_DIR"

record_host_termination() {
    local signal="$1"
    {
        printf 'host_signal=%s\n' "$signal"
        printf 'host_termination_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    } > "$RUN_DIR/host-termination.txt"
    case "$signal" in
        HUP) exit 129 ;;
        INT) exit 130 ;;
        TERM) exit 143 ;;
    esac
}

trap 'record_host_termination HUP' HUP
trap 'record_host_termination INT' INT
trap 'record_host_termination TERM' TERM

docker_args=(
    docker run --rm
    --network none
    --user "$(id -u):$(id -g)"
    -e "FINAL_ARCH=$ARCH"
    -e "FINAL_QEMU_NAME=$qemu_name"
    -e "FINAL_TIMEOUT_SECONDS=$TIMEOUT_SECONDS"
    -e "FINAL_PLATFORM_TIMEOUT_SECONDS=$PLATFORM_TIMEOUT_SECONDS"
    -e "FINAL_RUN_KIND=$RUN_KIND"
    -e "FINAL_KERNEL_SHA=$kernel_sha"
    -e "FINAL_IMAGE_SHA=$image_sha"
    -e "FINAL_SHARE_ATTESTATION_SHA=$share_attestation_sha"
    -e "FINAL_CONTAINER_ID=$actual_image_id"
    -e "FINAL_QEMU_SHA=$qemu_sha"
    -v "$KERNEL:/input/kernel:ro"
    -v "$TEST_IMAGE:/input/sdcard.img:ro"
    -v "$QEMU_ROOT:/opt/qemu921:ro"
    -v "$SOURCE_DIR:/official-source:ro"
    -v "$RUN_DIR:/evidence"
    "$CONTEST_IMAGE"
    bash -c
)

read -r -d '' container_script <<'EOF' || true
set -euo pipefail

qemu="/opt/qemu921/bin/$FINAL_QEMU_NAME"
qemu_version="$("$qemu" --version | sed -n '1p')"
case "$qemu_version" in
    *"9.2.1"*) ;;
    *)
        echo "FAIL: expected QEMU 9.2.1, got: $qemu_version" >&2
        exit 2
        ;;
esac

OJ_MEM="${OJ_MEM:-8G}"
OJ_SMP="${OJ_SMP:-8}"
if test "${OJ_SNAPSHOT:-1}" = 1; then
    SNAPSHOT_ARG=(-snapshot)
else
    SNAPSHOT_ARG=()
fi
if test "$FINAL_ARCH" = rv; then
    qemu_args=(
        -L /opt/qemu921/share/qemu
        -machine virt
        -kernel /input/kernel
        -m "$OJ_MEM"
        -nographic
        -smp "$OJ_SMP"
        -bios default
        "${SNAPSHOT_ARG[@]}"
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
        -m "$OJ_MEM"
        -nographic
        -smp "$OJ_SMP"
        "${SNAPSHOT_ARG[@]}"
        -drive file=/input/sdcard.img,if=none,format=raw,id=x0
        -device virtio-blk-pci,drive=x0
        -no-reboot
        -device virtio-net-pci,netdev=net0
        -netdev user,id=net0
        -rtc base=utc
    )
fi

{
    printf 'OFFICIAL_SOURCE_HEAD=%s\n' \
        'b5ec6ef8497e1818cbdec3b54bb722f036e57972'
    printf 'OFFICIAL_SOURCE_TREE=%s\n' \
        '48bf203392eff13d85e7ad51674be4e615c4c2f1'
    printf 'OFFICIAL_ARCH=%s\n' "$FINAL_ARCH"
    printf 'OFFICIAL_RUN_KIND=%s\n' "$FINAL_RUN_KIND"
    printf 'OFFICIAL_KERNEL_SHA256=%s\n' "$FINAL_KERNEL_SHA"
    printf 'OFFICIAL_IMAGE_SHA256=%s\n' "$FINAL_IMAGE_SHA"
    printf 'OFFICIAL_SHARE_ATTESTATION_SHA256=%s\n' \
        "$FINAL_SHARE_ATTESTATION_SHA"
    printf 'OFFICIAL_CONTAINER_ID=%s\n' "$FINAL_CONTAINER_ID"
    printf 'OFFICIAL_QEMU_VERSION=%s\n' "$qemu_version"
    printf 'OFFICIAL_QEMU_SHA256=%s\n' "$FINAL_QEMU_SHA"
    printf 'OFFICIAL_MEMORY=8G\nOFFICIAL_SMP=8\n'
    printf 'OFFICIAL_PLATFORM_TOTAL_TIMEOUT_SECONDS=%s\n' \
        "$FINAL_PLATFORM_TIMEOUT_SECONDS"
    printf 'OFFICIAL_HOST_TIMEOUT_SECONDS=%s\n' "$FINAL_TIMEOUT_SECONDS"
    printf 'OFFICIAL_QEMU_COMMAND='
    printf ' %q' "$qemu" "${qemu_args[@]}"
    printf '\n'
} | tee /evidence/run-metadata.txt

set +e
timeout "$FINAL_TIMEOUT_SECONDS" "$qemu" "${qemu_args[@]}" \
    2>&1 | tee /evidence/serial.log
qemu_status=${PIPESTATUS[0]}
set -e

printf '%s\n' "$qemu_status" > /evidence/qemu-status.txt
python3 /official-source/judge/judge_cagent-glibc.py \
    < /evidence/serial.log > /evidence/cagent-judge.json
python3 /official-source/judge/judge_buildstorm-glibc.py \
    /evidence/serial.log > /evidence/buildstorm-judge.json \
    2> /evidence/buildstorm-judge.stderr
sha256sum /evidence/serial.log > /evidence/serial.log.sha256

test "$qemu_status" -eq 0 || {
    echo "FAIL: QEMU exited with status $qemu_status" >&2
    exit 1
}
if grep -Fq "panic: '" /evidence/serial.log; then
    echo "FAIL: guest kernel panic detected" >&2
    exit 1
fi

echo "CAPTURE_COMPLETE: QEMU exited 0; judge JSON determines test acceptance"
EOF

set +e
"${docker_args[@]}" "$container_script"
container_status=$?
set -e

set +e
"$VALIDATOR" --arch "$ARCH" --evidence-dir "$RUN_DIR" --kernel "$KERNEL" \
    > "$RUN_DIR/buildstorm-validator.stdout" \
    2> "$RUN_DIR/buildstorm-validator.stderr"
validator_status=$?
set -e
printf '%s\n' "$validator_status" > "$RUN_DIR/buildstorm-validator.exit"

if test "$container_status" -ne 0; then
    exit "$container_status"
fi
if test "$validator_status" -ne 0; then
    echo "FAIL: BuildStorm evidence validator rejected this replay" >&2
    exit 1
fi

echo "ACCEPTANCE_VALIDATOR: BuildStorm evidence accepted"
