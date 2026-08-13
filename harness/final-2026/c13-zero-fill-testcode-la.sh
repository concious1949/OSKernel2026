#!/bin/sh

# C13 minimal post-CAgent zero-fill regression (la). No `set -e`: a red
# (exit 1) must still print the group END so the guest shuts down cleanly.

echo '#### OS COMP TEST GROUP START buildstorm-glibc ####'
echo 'C13-PROBE before'
ls -l /glibc/c13-zero-fill-test-la 2>/dev/null || true
/glibc/c13-zero-fill-test-la
rc=$?
echo "C13-PROBE after rc=$rc"
echo "c13-zero-fill exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm-glibc ####'
exit 0
