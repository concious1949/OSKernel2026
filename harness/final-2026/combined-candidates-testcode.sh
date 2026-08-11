#!/bin/sh

# Combined C239+C240+C242 focused contract guest group script (integration
# validation). Runs the three focused tests in one guest boot. No `set -e`:
# a red (exit 1) must still print the group END so the guest shuts down
# cleanly and the host can capture the FAIL markers.
# Binaries live in /glibc on the test image (the /bin -> /glibc symlink is
# not followed for exec by the kernel; /glibc/... is the proven path).

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/futex-lost-wake-la
echo "futex-lost-wake exit=$?"
/glibc/dma-bounce-la
echo "dma-bounce exit=$?"
/glibc/sigill-test-la
echo "sigill-test exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
