#!/bin/sh

# libm/FPU focused contract guest group.
# No `set -e`: a red (exit 1 or 3) must still print the group END.
# exit 3 from libm-fp-la means the SIGSEGV handler fired (reproduced).

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/libm-fp-la
echo "libm-fp exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
