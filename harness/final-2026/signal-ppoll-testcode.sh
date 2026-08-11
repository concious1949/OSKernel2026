#!/bin/sh

# SIGCHLD -> handler -> self-pipe -> ppoll focused contract guest group script (la variant; binary suffixed -la). No
# `set -e`: a red (exit 1) must still print the group END so the guest
# shuts down cleanly and the host can capture the FAIL markers. Absolute
# path; binaries live in /glibc on the test image (the /bin -> /glibc
# symlink is not followed for exec by the kernel; /glibc/... is the proven
# path).

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/signal-ppoll-repro-la
rc=$?
echo "signal-ppoll exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
