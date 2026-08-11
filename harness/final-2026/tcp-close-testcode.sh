#!/bin/sh
# TCP close/EOF focused reproducer — runs the three-part test suite.
# The test binary (tcp-close-test) is injected via debugfs alongside
# this script.  This script replaces buildstorm_testcode.sh and uses
# the "buildstorm" marker group to match the filename convention.
#
# The END marker is emitted unconditionally so the watchdog can
# synthesize a group-end line even on script crash.  The script exits
# with the real test exit code.
echo "#### OS COMP TEST GROUP START buildstorm ####"

echo "=== Running TCP close/EOF test suite ==="
./tcp-close-test
RC=$?
echo "=== exit=$RC ==="

if [ $RC -eq 0 ]; then
    echo "testcase buildstorm tcp-close pass 0"
else
    echo "testcase buildstorm tcp-close reject 0"
fi

echo "#### OS COMP TEST GROUP END buildstorm ####"
exit $RC
