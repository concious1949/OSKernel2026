#!/bin/sh

# C7 focused SA_SIGINFO / rt_sigframe contract guest group script
# (RISC-V64 variant; binary suffixed -rv). No `set -e`: a red (exit 1) must
# still print the group END so the guest shuts down cleanly and the host can
# capture the FAIL markers. Absolute path. Binaries live in /glibc on the
# test image (the /bin -> /glibc symlink is not followed for exec by the
# kernel; /glibc/... is the proven path).

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/siginfo-test-rv
rc=$?
echo "siginfo-test exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
