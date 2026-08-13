#!/usr/bin/env bash
# Negative tests for validate-c12-cagent-first.py (C12).
#
# Builds a synthetic GREEN fixture (base serial + metadata + status files),
# asserts the validator accepts it, then applies one mutation per case and
# asserts the validator REJECTS every case: reversed group order, missing /
# duplicate / foreign testcase, any reject, missing END, bad group exit code,
# wrong memory / vCPU / -snapshot in the metadata command, missing
# toolchain/minibuild OK, missing BUILDSTORM_BEGIN (RV), panic line, wrong
# qemu-status, wrong classification.
#
# Usage: bash harness/final-2026/test-c12-validator-negative.sh
#   Env: VALIDATOR, JUDGE, WORKDIR (default: $CLAUDE_JOB_DIR/tmp or /tmp),
#        ARCH (default rv).
# Exit: 0 all cases behaved; 1 any case misbehaved; 2 usage.

set -uo pipefail
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VALIDATOR="${VALIDATOR:-$SCRIPT_DIR/validate-c12-cagent-first.py}"
JUDGE="${JUDGE:-$ROOT/2026OSImage-Pub/.local/official-assets/b5ec6ef8/source/judge/judge_cagent-glibc.py}"
ARCH="${ARCH:-rv}"
WORKDIR="${WORKDIR:-${CLAUDE_JOB_DIR:-/tmp}/c12-neg-$$}"

test -f "$VALIDATOR" || { echo "FAIL: validator missing: $VALIDATOR" >&2; exit 2; }
test -f "$JUDGE" || { echo "FAIL: judge missing: $JUDGE" >&2; exit 2; }
mkdir -p "$WORKDIR"

failures=0
run_case() {
    local name="$1"; shift
    local expect="$1"; shift
    python3 "$VALIDATOR" --serial "$WORKDIR/serial.log" --metadata "$WORKDIR/metadata.txt" \
        --arch "$ARCH" --qemu-status "$WORKDIR/qemu-status.txt" \
        --termination-reason "$WORKDIR/termination-reason.txt" --judge "$JUDGE" \
        > "$WORKDIR/$name.verdict" 2>&1
    local rc=$?
    if [ "${DEBUG_NEG:-0}" = 1 ]; then
        echo "--- $name: rc=$rc serial head:" >&2
        head -3 "$WORKDIR/serial.log" >&2
        grep -c "testcase cagent" "$WORKDIR/serial.log" >&2
    fi
    if [ "$expect" = GREEN ]; then
        if [ "$rc" -eq 0 ]; then
            echo "[PASS] $name: GREEN as expected"
        else
            echo "[FAIL] $name: expected GREEN, got rc=$rc"
            failures=$((failures + 1))
        fi
    else
        if [ "$rc" -ne 0 ]; then
            echo "[PASS] $name: RED as expected (rc=$rc)"
        else
            echo "[FAIL] $name: expected RED, got GREEN"
            failures=$((failures + 1))
        fi
    fi
}

write_base() {
    cat > "$WORKDIR/serial.log" <<'EOF'
#### OS COMP TEST GROUP START cagent-glibc ####
testcase cagent factorial pass 683
testcase cagent date pass 933
testcase cagent network pass 991
testcase cagent cpu pass 896
testcase cagent kernel pass 900
testcase cagent fs-create pass 838
testcase cagent fs-readwrite pass 858
testcase cagent fs-directory pass 1299
testcase cagent fs-search pass 1064
testcase cagent fs-usage pass 833
#### OS COMP TEST GROUP END cagent-glibc ####
initproc watchdog: group cagent-glibc finished in 3s (exited, code 0)
#### OS COMP TEST GROUP START buildstorm-glibc ####
TOOLCHAIN_RESULT status=OK
MINIBUILD_RESULT status=OK
BUILDSTORM_BEGIN mode=multi
EOF
    cat > "$WORKDIR/metadata.txt" <<EOF
RUN_ID=c12-cagent-first-$ARCH-negtest
ARCH=$ARCH
CLASSIFICATION=oj-shape-diagnostic (negative-test fixture)
QEMU_CMD=$([ "$ARCH" = rv ] && echo "qemu-system-riscv64 -machine virt -kernel kernel-rv -m 16G -nographic -smp 8 -bios default -drive file=sdcard-rv.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -no-reboot -device virtio-net-device,netdev=net -netdev user,id=net -rtc base=utc" || echo "qemu-system-loongarch64 -kernel kernel-la -m 36G -nographic -smp 12 -drive file=sdcard-la.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0 -no-reboot -device virtio-net-pci,netdev=net0 -netdev user,id=net0 -rtc base=utc")
EOF
    printf '143\n' > "$WORKDIR/qemu-status.txt"
    printf 'required-evidence-plus-timed-window\n' > "$WORKDIR/termination-reason.txt"
}

write_base
run_case "positive-base" GREEN

# positive with the local-image marker family (BUILDSTORM_*)
sed -i 's/^TOOLCHAIN_RESULT status=OK$/BUILDSTORM_TOOLCHAIN ok/; s/^MINIBUILD_RESULT status=OK$/BUILDSTORM_MINIBUILD ok/' "$WORKDIR/serial.log"
run_case "positive-base-localmarkers" GREEN
write_base

# 1. reversed group order: move the cagent START line after the buildstorm
# START line (swap the two START lines).
python3 - "$WORKDIR/serial.log" <<'PYEOF'
import sys
path = sys.argv[1]
lines = open(path).read().splitlines(keepends=True)
idx_ca = next(i for i, l in enumerate(lines) if "OS COMP TEST GROUP START cagent" in l)
idx_bs = next(i for i, l in enumerate(lines) if "OS COMP TEST GROUP START buildstorm" in l)
lines[idx_ca], lines[idx_bs] = lines[idx_bs], lines[idx_ca]
open(path, "w").writelines(lines)
PYEOF
run_case "order-reversed" RED
write_base

# 2. missing testcase
sed -i '/testcase cagent factorial pass/d' "$WORKDIR/serial.log"
run_case "missing-testcase" RED
write_base

# 3. duplicate testcase
sed -i '0,/testcase cagent date pass/a testcase cagent date pass 1000' "$WORKDIR/serial.log"
run_case "duplicate-testcase" RED
write_base

# 4. one reject
sed -i 's/testcase cagent cpu pass/testcase cagent cpu reject/' "$WORKDIR/serial.log"
run_case "reject-testcase" RED
write_base

# 5. missing END
sed -i '/OS COMP TEST GROUP END cagent/d' "$WORKDIR/serial.log"
run_case "missing-end" RED
write_base

# 6. wrong memory
sed -i 's/-m 16G/-m 8G/; s/-m 36G/-m 8G/' "$WORKDIR/metadata.txt"
run_case "wrong-memory" RED
write_base

# 7. wrong vCPU
sed -i 's/-smp 8/-smp 4/; s/-smp 12/-smp 4/' "$WORKDIR/metadata.txt"
run_case "wrong-vcpu" RED
write_base

# 8. -snapshot present
sed -i 's/-rtc base=utc/-snapshot -rtc base=utc/' "$WORKDIR/metadata.txt"
run_case "snapshot-present" RED
write_base

# 9. missing toolchain OK
sed -i '/TOOLCHAIN_RESULT status=OK/d' "$WORKDIR/serial.log"
run_case "missing-toolchain-ok" RED
write_base

# 10. panic line
printf '%s\n' "panic: 'called Option::unwrap() on a None value'" >> "$WORKDIR/serial.log"
run_case "panic-line" RED
write_base

# 11. qemu-status 124
printf '124\n' > "$WORKDIR/qemu-status.txt"
run_case "qemu-status-124" RED
write_base

# 12. wrong classification
sed -i 's/CLASSIFICATION=oj-shape-diagnostic (negative-test fixture)/CLASSIFICATION=official/' "$WORKDIR/metadata.txt"
run_case "classification-official" RED
write_base

# 13. missing BUILDSTORM_BEGIN (RV-specific)
if [ "$ARCH" = rv ]; then
    sed -i '/BUILDSTORM_BEGIN mode=multi/d' "$WORKDIR/serial.log"
    run_case "missing-begin-rv" RED
    write_base
fi

# 14. foreign testcase name
printf 'testcase cagent bogus pass 1\n' >> "$WORKDIR/serial.log"
run_case "foreign-testcase" RED
write_base

# 15. bad group exit code
sed -i 's/(exited, code 0)/(exited, code 124)/' "$WORKDIR/serial.log"
run_case "bad-group-exit-code" RED
write_base

# 16. missing MINIBUILD OK
sed -i '/MINIBUILD_RESULT status=OK/d' "$WORKDIR/serial.log"
run_case "missing-minibuild-ok" RED
write_base

rm -rf "$WORKDIR"
if [ "$failures" -eq 0 ]; then
    echo "NEGATIVE_TESTS: ALL PASS"
    exit 0
fi
echo "NEGATIVE_TESTS: $failures FAILURES"
exit 1
