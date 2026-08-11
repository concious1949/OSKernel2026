#!/usr/bin/env bash

set -euo pipefail

script_dir="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
validator="$script_dir/validate-buildstorm-evidence.py"
evidence_root=""

usage() {
    echo "Usage: $0 [--evidence-dir DIR]" >&2
}

while test "$#" -gt 0; do
    case "$1" in
        --evidence-dir)
            test "$#" -ge 2 || { usage; exit 2; }
            evidence_root="$2"
            shift 2
            ;;
        *)
            usage
            exit 2
            ;;
    esac
done

if test -z "$evidence_root"; then
    evidence_root="$(mktemp -d "${TMPDIR:-/tmp}/buildstorm-validator.XXXXXX")"
    trap 'rm -rf "$evidence_root"' EXIT HUP INT TERM
else
    test ! -e "$evidence_root/cases" || {
        echo "FAIL: refusing to overwrite $evidence_root/cases" >&2
        exit 1
    }
    mkdir -p "$evidence_root"
fi

cases_root="$evidence_root/cases"
mkdir -p "$cases_root"

make_kernel() {
    local path="$1"
    local machine="$2"

    truncate -s 500000 "$path"
    if test "$machine" = riscv; then
        printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\002\000\363\000' |
            dd of="$path" bs=1 conv=notrunc status=none
    else
        printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\002\000\002\001' |
            dd of="$path" bs=1 conv=notrunc status=none
    fi
}

write_judge() {
    local path="$1"
    local compile_pass="$2"

    printf '%s\n' \
        '[{"name":"buildstorm env toolchain","pass":1,"total":1,"score":8.0},{"name":"buildstorm env minibuild","pass":1,"total":1,"score":12.0},{"name":"buildstorm compile ok","pass":'"$compile_pass"',"total":1,"score":40.0},{"name":"buildstorm compile time","pass":1,"total":1,"score":120.0}]' \
        > "$path"
}

write_case() {
    local name="$1"
    local arch="${2:-la}"
    local group="${3:-buildstorm}"
    local dir="$cases_root/$name"
    local kernel
    local kernel_sha
    local guest_arch
    local machine
    local qemu_name

    case "$group" in
        buildstorm|buildstorm-glibc)
            ;;
        *)
            echo "FAIL: unsupported synthetic BuildStorm group $group" >&2
            exit 2
            ;;
    esac

    case "$arch" in
        rv)
            kernel="$dir/kernel-rv"
            guest_arch=riscv64
            machine=riscv
            qemu_name=qemu-system-riscv64
            qemu_sha=bd581e3b0ff247d36c6d2cc36b60d677f1d8833188ef248cf77f04d2e4ad21d9
            image_sha=d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c
            ;;
        la)
            kernel="$dir/kernel-la"
            guest_arch=loongarch64
            machine=loongarch
            qemu_name=qemu-system-loongarch64
            qemu_sha=6715f6cea3aead8373ed957cbc016ecf4a3b355e1d9d8cb80a6dc4bfc4347d9c
            image_sha=d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5
            ;;
        *)
            echo "FAIL: unsupported synthetic arch $arch" >&2
            exit 2
            ;;
    esac

    mkdir -p "$dir"
    make_kernel "$kernel" "$machine"
    kernel_sha="$(sha256sum "$kernel" | awk '{print $1}')"
    printf '%s\n' 0 > "$dir/qemu-status.txt"
    printf '%s\n' \
        'OFFICIAL_SOURCE_HEAD=b5ec6ef8497e1818cbdec3b54bb722f036e57972' \
        'OFFICIAL_SOURCE_TREE=48bf203392eff13d85e7ad51674be4e615c4c2f1' \
        "OFFICIAL_ARCH=$arch" \
        'OFFICIAL_RUN_KIND=official' \
        "OFFICIAL_KERNEL_SHA256=$kernel_sha" \
        "OFFICIAL_IMAGE_SHA256=$image_sha" \
        'OFFICIAL_CONTAINER_ID=sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac' \
        'OFFICIAL_QEMU_VERSION=QEMU emulator version 9.2.1' \
        "OFFICIAL_QEMU_SHA256=$qemu_sha" \
        'OFFICIAL_MEMORY=8G' \
        'OFFICIAL_SMP=8' \
        'OFFICIAL_PLATFORM_TOTAL_TIMEOUT_SECONDS=3000' \
        'OFFICIAL_HOST_TIMEOUT_SECONDS=3000' \
        "OFFICIAL_QEMU_COMMAND= /opt/qemu/bin/$qemu_name -m 8G -smp 8 -snapshot" \
        > "$dir/run-metadata.txt"
    printf '%s\n' \
        "#### OS COMP TEST GROUP START $group ####" \
        'BUILDSTORM_TOOLCHAIN ok' \
        'BUILDSTORM_MINIBUILD ok' \
        "BUILDSTORM_COMPILE mode=multi ok=true elapsed_s=1200.0 cores=8 bytes=600000 arch=$guest_arch" \
        "#### OS COMP TEST GROUP END $group ####" \
        "initproc watchdog: group $group finished in 1201s (exited, code 0)" \
        '[ INFO] Shutting down...' \
        > "$dir/serial.log"
    write_judge "$dir/buildstorm-judge.json" 1
}

expect() {
    local name="$1"
    local expected="$2"
    local arch="${3:-la}"
    local dir="$cases_root/$name"
    local status

    set +e
    "$validator" --arch "$arch" --evidence-dir "$dir" --kernel "$dir/kernel-$arch" \
        > "$dir/validator.stdout" 2> "$dir/validator.stderr"
    status=$?
    set -e

    case "$expected" in
        pass)
            test "$status" -eq 0 || {
                cat "$dir/validator.stdout" "$dir/validator.stderr" >&2
                echo "FAIL: $name should have passed" >&2
                exit 1
            }
            ;;
        fail)
            test "$status" -ne 0 || {
                cat "$dir/validator.stdout" "$dir/validator.stderr" >&2
                echo "FAIL: $name should have been rejected" >&2
                exit 1
            }
            ;;
    esac
    printf '%s status=%s expected=%s\n' "$name" "$status" "$expected" | tee "$dir/result.txt"
}

write_case genuine-green la
expect genuine-green pass la

write_case rv-genuine-green rv
expect rv-genuine-green pass rv

write_case official-glibc-group-green la buildstorm-glibc
expect official-glibc-group-green pass la

write_case judge-red la
write_judge "$cases_root/judge-red/buildstorm-judge.json" 0
expect judge-red fail

write_case status-124 la
printf '%s\n' 124 > "$cases_root/status-124/qemu-status.txt"
expect status-124 fail

write_case status-0-host-term la
printf '%s\n' 'signal=TERM' > "$cases_root/status-0-host-term/host-termination.txt"
expect status-0-host-term fail

write_case missing-normal-shutdown la
sed -i '/Shutting down\.\.\./d' "$cases_root/missing-normal-shutdown/serial.log"
expect missing-normal-shutdown fail

write_case artifact-too-small la
sed -i 's/bytes=600000/bytes=499999/' "$cases_root/artifact-too-small/serial.log"
expect artifact-too-small fail

write_case fatal-targettuple la
printf '%s\n' "thread 'rustc' panicked at TargetTuple" >> "$cases_root/fatal-targettuple/serial.log"
expect fatal-targettuple fail

write_case kernel-arch-mismatch la
make_kernel "$cases_root/kernel-arch-mismatch/kernel-la" riscv
kernel_sha="$(sha256sum "$cases_root/kernel-arch-mismatch/kernel-la" | awk '{print $1}')"
sed -i "s/^OFFICIAL_KERNEL_SHA256=.*/OFFICIAL_KERNEL_SHA256=$kernel_sha/" \
    "$cases_root/kernel-arch-mismatch/run-metadata.txt"
expect kernel-arch-mismatch fail

write_case wrong-container-id la
sed -i 's/^OFFICIAL_CONTAINER_ID=.*/OFFICIAL_CONTAINER_ID=sha256:deadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef/' \
    "$cases_root/wrong-container-id/run-metadata.txt"
expect wrong-container-id fail

write_case wrong-qemu-sha la
sed -i 's/^OFFICIAL_QEMU_SHA256=.*/OFFICIAL_QEMU_SHA256=0000000000000000000000000000000000000000000000000000000000000000/' \
    "$cases_root/wrong-qemu-sha/run-metadata.txt"
expect wrong-qemu-sha fail

write_case wrong-image-sha rv
sed -i 's/^OFFICIAL_IMAGE_SHA256=.*/OFFICIAL_IMAGE_SHA256=1111111111111111111111111111111111111111111111111111111111111111/' \
    "$cases_root/wrong-image-sha/run-metadata.txt"
expect wrong-image-sha fail rv

write_case wrong-qemu-version la
sed -i 's/^OFFICIAL_QEMU_VERSION=.*/OFFICIAL_QEMU_VERSION=QEMU emulator version 8.2.0/' \
    "$cases_root/wrong-qemu-version/run-metadata.txt"
expect wrong-qemu-version fail

# ---- Runner pre-flight checks (no QEMU launch) ----

runner="$script_dir/run-official-final.sh"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/runner-flight.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT HUP INT TERM

expect_runner_fail() {
    local name="$1"
    local expected_fragment="$2"
    local arch="$3"
    shift 3
    set +e
    env "$@" "$runner" "$arch" > "$scratch/$name.stdout" 2> "$scratch/$name.stderr"
    status=$?
    set -e
    if test "$status" -eq 0; then
        echo "FAIL: $name should have been rejected by the runner" >&2
        exit 1
    fi
    if test -n "$expected_fragment" &&
        ! grep -Fq "$expected_fragment" "$scratch/$name.stdout" "$scratch/$name.stderr"; then
        echo "FAIL: $name did not fail with '$expected_fragment'" >&2
        cat "$scratch/$name.stdout" "$scratch/$name.stderr" >&2
        exit 1
    fi
    printf '%s status=%s fragment=%s\n' "$name" "$status" "$expected_fragment" |
        tee "$scratch/$name.result.txt"
}

mkdir -p "$scratch/assets/logs" "$scratch/assets/work/images"
printf 'x' > "$scratch/assets/work/images/sdcard-rv-pub.img"
printf 'x' > "$scratch/kernel-rv"
printf 'x' > "$scratch/kernel-la"

expect_runner_fail runner-path-run-id 'RUN_ID must be a single non-empty directory name' rv \
    RUN_ID=../escape OFFICIAL_ASSET_ROOT="$scratch/assets" LOG_ROOT="$scratch/assets/logs"
expect_runner_fail runner-path-log-root 'LOG_ROOT must not contain traversal components' rv \
    OFFICIAL_ASSET_ROOT="$scratch/assets" LOG_ROOT="$scratch/assets/logs/../logs2"
expect_runner_fail runner-missing-source 'official source clone missing' rv \
    KERNEL="$scratch/kernel-rv" TEST_IMAGE="$scratch/assets/work/images/sdcard-rv-pub.img" \
    OFFICIAL_ASSET_ROOT="$scratch/assets" LOG_ROOT="$scratch/assets/logs" ALLOW_DIAGNOSTIC_IMAGE=1

mkdir -p "$scratch/qemu-wrong/bin" "$scratch/qemu-wrong/share/qemu"
cp /bin/true "$scratch/qemu-wrong/bin/qemu-system-riscv64"
expect_runner_fail runner-wrong-qemu 'QEMU qemu-system-riscv64 SHA256 is' rv \
    KERNEL="$scratch/kernel-rv" TEST_IMAGE="$scratch/assets/work/images/sdcard-rv-pub.img" \
    OFFICIAL_ASSET_ROOT="$scratch/assets" LOG_ROOT="$scratch/assets/logs" ALLOW_DIAGNOSTIC_IMAGE=1 \
    QEMU_921_ROOT="$scratch/qemu-wrong"

expect_runner_fail runner-wrong-container-id 'cannot inspect contest image' rv \
    CONTEST_IMAGE="zhouzhouyi/os-contest:nonexistent-tag-20260809"

# Identity: every genuine validator case passes, every forged case is rejected.
if ! grep -Fq 'PASS: legacy and official buildstorm-glibc green evidence accepted' \
    "$evidence_root/test-summary.txt" 2>/dev/null; then
    printf '%s\n' 'PASS: legacy and official buildstorm-glibc green evidence accepted; judge red, status 124, host TERM, missing shutdown, artifact, fatal, ELF mismatch, wrong container ID, wrong QEMU SHA, wrong image SHA, and wrong QEMU version rejected; runner pre-flight rejects path traversal, missing source clone, and wrong QEMU binary.' | tee "$evidence_root/test-summary.txt"
fi
