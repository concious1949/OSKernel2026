#!/bin/sh

# C244 focused blocking-wait4 chain guest group script (rv variant; binary suffixed -rv). No
# `set -e`: a red (exit 1) must still print the group END so the guest
# shuts down cleanly and the host can capture the FAIL markers. Absolute
# path; binaries live in /glibc on the test image (the /bin -> /glibc
# symlink is not followed for exec by the kernel; /glibc/... is the proven
# path).

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/wait4-chain-test-rv
rc=$?
echo "wait4-chain exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
