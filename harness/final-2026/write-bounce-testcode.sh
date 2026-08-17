#!/bin/sh

# C15 write-bounce regression guest group.
# No `set -e`: a red (exit 1) must still print the group END.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/write-bounce-repro
echo "write-bounce-repro exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
