#!/bin/sh

# Jobserver token/pipe focused contract guest group. No `set -e`: a red
# (exit 1) must still print the group END so the guest shuts down cleanly.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/jobserver-token
echo "jobserver-token exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
