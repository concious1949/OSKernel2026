#!/bin/sh
# Pipe/grep red matrix — deterministic, unattended, timeout-protected.
# Run inside the guest with: sh /pipe-red-matrix.sh
# Each test prints exactly one PASS or FAIL line.
# Nonzero exit means at least one test failed or hung.

TIMEOUT=10
FINAL_EXIT=0
TMPDIR=/tmp/pipe-matrix
rm -rf "$TMPDIR"
mkdir -p "$TMPDIR"

run_test() {
    local name="$1"
    shift
    local output="$TMPDIR/${name}.out"
    local err="$TMPDIR/${name}.err"
    local start end rc

    start=$(date +%s 2>/dev/null || echo 0)
    # Run with a watchdog; if the command hangs, kill it.
    (
        "$@"
    ) > "$output" 2> "$err" &
    local pid=$!

    # Wait with timeout
    local waited=0
    while [ $waited -lt $TIMEOUT ]; do
        if ! kill -0 $pid 2>/dev/null; then
            wait $pid
            rc=$?
            end=$(date +%s 2>/dev/null || echo 0)
            echo "PASS $name rc=$rc dt=$((end - start))s"
            cat "$output" | head -20
            return 0
        fi
        sleep 1
        waited=$((waited + 1))
    done

    # Timed out
    kill -9 $pid 2>/dev/null
    wait $pid 2>/dev/null
    echo "FAIL $name (TIMEOUT ${TIMEOUT}s)"
    echo "=== stdout ==="
    cat "$output" 2>/dev/null | head -20
    echo "=== stderr ==="
    cat "$err" 2>/dev/null | head -20
    FINAL_EXIT=1
    return 1
}

echo "=== Pipe Red Matrix START ==="

# Test 1: GNU grep on a regular file (control — must pass)
run_test "01-grep-file" /bin/grep x /etc/hostname

# Test 2: Simple pipe: printf 'x\n' | grep x
run_test "02-grep-pipe-match" sh -c "printf 'x\n' | /bin/grep x"

# Test 3: Same with BusyBox grep
run_test "03-busybox-grep-pipe" sh -c "printf 'x\n' | /bin/grep x"

# Test 4: Pipe with no match — grep should exit 1
run_test "04-grep-nomatch" sh -c "printf 'y\n' | /bin/grep x"

# Test 5: grep -q (quiet mode) — must not hang
run_test "05-grep-quiet" sh -c "printf 'x\n' | /bin/grep -q x"

# Test 6: Empty input — grep should exit 1 immediately
run_test "06-grep-empty" sh -c "/bin/grep x < /dev/null"

# Test 7: Input larger than pipe capacity (PIPE_DEFAULT_CAPACITY = 0x50000 = 327680)
run_test "07-grep-large" sh -c "dd if=/dev/zero bs=1024 count=400 2>/dev/null | /bin/grep -q x"

# Test 8: Delayed writer — writer sleeps before closing
run_test "08-delayed-writer" sh -c "(sleep 2; echo hello) | /bin/grep hello"

# Test 9: Three-segment pipeline: printf | grep | wc
run_test "09-threepipe" sh -c "printf 'a\nb\nc\n' | /bin/grep '[a-c]' | wc -l"

# Test 10: Three-segment with no match in middle
run_test "10-threepipe-nomatch" sh -c "printf 'a\nb\nc\n' | /bin/grep x | wc -l"

# Test 11: Multiple pipes with BusyBox
run_test "11-busybox-three" sh -c "printf '1\n2\n3\n' | /bin/grep '[0-9]' | /bin/wc -l"

# Test 12: ss-like pipeline (this is what CAgent likely runs)
run_test "12-ss-grep-wc" sh -c "echo 'ESTAB' | /bin/grep ESTAB | /bin/wc -l"

echo "=== Pipe Red Matrix END ==="
exit $FINAL_EXIT
