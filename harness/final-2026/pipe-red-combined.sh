#!/bin/sh
# Combined pipe red test — shell matrix AND C reproducer.
# Replaces buildstorm_testcode.sh, uses the "buildstorm" marker group.
# The C binary (pipe-red-test) must be at /glibc/pipe-red-test.

echo "#### OS COMP TEST GROUP START buildstorm ####"

echo "=== Pipe Red Matrix START ==="
OVERALL_RC=0
TMPDIR=/tmp/pipe-matrix
rm -rf "$TMPDIR"
mkdir -p "$TMPDIR"

run_test() {
    local name="$1"
    shift
    local output="$TMPDIR/${name}.out"
    local err="$TMPDIR/${name}.err"
    local rc=0
    local waited=0
    local TIMEOUT=10

    (
        "$@"
    ) > "$output" 2> "$err" &
    local pid=$!

    while [ $waited -lt $TIMEOUT ]; do
        if ! kill -0 $pid 2>/dev/null; then
            wait $pid
            rc=$?
            echo "PASS $name rc=$rc"
            return 0
        fi
        sleep 1
        waited=$((waited + 1))
    done

    kill -9 $pid 2>/dev/null
    wait $pid 2>/dev/null
    echo "FAIL $name (TIMEOUT ${TIMEOUT}s)"
    echo "=== stdout ==="
    cat "$output" 2>/dev/null | head -10
    echo "=== stderr ==="
    cat "$err" 2>/dev/null | head -10
    OVERALL_RC=1
    return 1
}

# T1: GNU grep on regular file
run_test "01-grep-file" /bin/grep x /etc/hostname

# T2: printf 'x\n' | grep x
run_test "02-grep-pipe" sh -c "printf 'x\n' | /bin/grep x"

# T3: BusyBox grep pipe
run_test "03-bb-grep" sh -c "printf 'x\n' | /bin/grep x"

# T4: No match — grep exits 1
run_test "04-grep-nomatch" sh -c "printf 'y\n' | /bin/grep x"

# T5: grep -q
run_test "05-grep-q" sh -c "printf 'x\n' | /bin/grep -q x"

# T6: Empty input
run_test "06-grep-empty" sh -c "/bin/grep x < /dev/null"

# T7: Large input (> pipe capacity 320KB)
run_test "07-grep-large" sh -c "dd if=/dev/zero bs=1024 count=400 2>/dev/null | /bin/grep -q x"

# T8: Delayed writer
run_test "08-delayed" sh -c "(sleep 2; echo hello) | /bin/grep hello"

# T9: Three-segment: printf | grep | wc
run_test "09-threepipe" sh -c "printf 'a\nb\nc\n' | /bin/grep '[a-c]' | wc -l"

# T10: Three-segment no match
run_test "10-threepipe-nomatch" sh -c "printf 'a\nb\nc\n' | /bin/grep x | wc -l"

# T11: ss-like pipeline
run_test "11-ss-grep-wc" sh -c "echo 'ESTAB' | /bin/grep ESTAB | /bin/wc -l"

echo "=== Pipe Red Matrix END ==="

# Run C reproducer
echo "=== C reproducer START ==="
if [ -x /glibc/pipe-red-test ]; then
    /glibc/pipe-red-test
    C_RC=$?
    echo "=== C reproducer exit=$C_RC ==="
    if [ $C_RC -ne 0 ]; then
        OVERALL_RC=1
    fi
else
    echo "=== C reproducer SKIP (binary not found) ==="
fi

if [ $OVERALL_RC -eq 0 ]; then
    echo "testcase buildstorm pipe-red pass 0"
else
    echo "testcase buildstorm pipe-red reject 0"
fi

echo "#### OS COMP TEST GROUP END buildstorm ####"
exit $OVERALL_RC
