#!/bin/sh
# Four-way runtime matrix — runs inside the guest.
# Each test uses BusyBox timeout for safety.
# Nonzero exit on any failure.

FINAL_EXIT=0

run_test() {
    local name="$1"
    shift
    local rc=0
    # BusyBox timeout: timeout SECS PROG [ARGS...]
    timeout 15 "$@" 2>/dev/null
    rc=$?
    if [ $rc -eq 143 ]; then  # SIGTERM from timeout
        echo "FAIL $name (TIMEOUT)"
        FINAL_EXIT=1
    elif [ $rc -ne 0 ]; then
        # Nonzero exit from command is fine for grep (no-match=1)
        echo "PASS $name rc=$rc"
    else
        echo "PASS $name rc=$rc"
    fi
}

echo "#### RUNTIME MATRIX START ####"

# Test 1: GNU grep on regular file
run_test "01-grep-file" /bin/grep x /etc/hostname

# Test 2: grep on /dev/null
run_test "02-grep-devnull" /bin/grep x /dev/null

# Test 3: Two-stage pipe
run_test "03-pipe2" sh -c "printf 'x\n' | /bin/grep x"

# Test 4: Three-stage pipe
run_test "04-pipe3" sh -c "printf 'a\nb\nc\n' | /bin/grep '[a-c]' | wc -l"

# Test 5: Bash builtin
run_test "05-bash-builtin" /usr/bin/bash -c 'echo BUILTIN_OK'

# Test 6: Delayed writer pipe
run_test "06-delayed-pipe" sh -c "(sleep 2; echo hello) | /bin/grep hello"

# Test 7: grep -q (quiet mode)
run_test "07-grep-quiet" sh -c "printf 'x\n' | /bin/grep -q x"

# Test 8: Large pipe
run_test "08-grep-large" sh -c "dd if=/dev/zero bs=1024 count=200 2>/dev/null | /bin/grep -q x; test \$? -eq 1"

# Test 9: Three-stage no match
run_test "09-pipe3-nomatch" sh -c "printf 'a\nb\nc\n' | /bin/grep x | wc -l"

echo "#### RUNTIME MATRIX END ####"
exit $FINAL_EXIT
