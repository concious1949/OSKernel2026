#!/bin/sh

# Exec-inherited pipe write-end EOF focused contract guest group.
# No `set -e`: a red (exit 1) must still print the group END.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/exec-pipe-eof
echo "exec-pipe-eof exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
