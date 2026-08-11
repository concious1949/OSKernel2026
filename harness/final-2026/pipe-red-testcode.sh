#!/bin/sh
# Pipe/grep red testcode — runs pipe-red-matrix.sh and pipe-red-test (C binary).
# This replaces buildstorm_testcode.sh and uses the "buildstorm" marker group.
#
# END marker is always emitted so the watchdog can synthesize a group-end
# line even on script crash.

echo "#### OS COMP TEST GROUP START buildstorm ####"

echo "=== Phase 1: Shell-based pipe matrix ==="
sh /glibc/pipe-red-matrix.sh
SHELL_RC=$?
echo "=== pipe-red-matrix exit=$SHELL_RC ==="

echo "=== Phase 2: Static C pipe reproducer ==="
/glibc/pipe-red-test
C_RC=$?
echo "=== pipe-red-test exit=$C_RC ==="

OVERALL_RC=0
if [ $SHELL_RC -ne 0 ] || [ $C_RC -ne 0 ]; then
    OVERALL_RC=1
fi

if [ $OVERALL_RC -eq 0 ]; then
    echo "testcase buildstorm pipe-red pass 0"
else
    echo "testcase buildstorm pipe-red reject 0"
fi

echo "#### OS COMP TEST GROUP END buildstorm ####"
exit $OVERALL_RC
