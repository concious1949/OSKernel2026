#!/bin/sh

# Root-dir-open abort mechanism focused contract guest group (designed
# 2026-08-17 from the LA round-2 capture: the buildstorm abort's failing
# write was EPERM on fd 22 opened at "/" O_RDWR|O_CLOEXEC).  No `set -e`:
# a red (exit 1) must still print the group END.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/fd-root-open
echo "fd-root-open exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
