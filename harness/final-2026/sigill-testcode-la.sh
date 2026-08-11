#!/bin/sh

# C240 focused SIGILL contract guest group script (la). No `set -e`: a red
# (exit 1) must still print the group END so the guest shuts down cleanly
# and the host can capture the FAIL markers. Absolute binary path.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/sigill-test-la
rc=$?
echo "sigill-test exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
