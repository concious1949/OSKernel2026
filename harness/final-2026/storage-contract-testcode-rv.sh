#!/bin/sh

# C11 storage-contract regression (rv). No `set -e`: a red (exit 1) must
# still print the group END so the guest shuts down cleanly.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/storage-contract-test-rv
rc=$?
echo "storage-contract exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
