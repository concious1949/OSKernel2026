#!/bin/sh

# C14-pivot MAP_FIXED-overlap repro guest group script. No `set -e`: a red
# (exit 1) must still print the group END so the guest shuts down cleanly
# and the host can capture the FAIL markers. DBG markers around the exec
# localize a hang to the stat / execve / binary-startup stage.

echo '#### OS COMP TEST GROUP START buildstorm ####'
if [ -x /glibc/mmap-fixed-overlap-rv ]; then
    echo "DBG: before exec mmap-fixed-overlap-rv"
    /glibc/mmap-fixed-overlap-rv
    rc=$?
    echo "DBG: after exec rc=$rc"
elif [ -x /glibc/mmap-fixed-overlap-la ]; then
    echo "DBG: before exec mmap-fixed-overlap-la"
    /glibc/mmap-fixed-overlap-la
    rc=$?
    echo "DBG: after exec rc=$rc"
else
    echo "MMOVL setup=NOBIN detail=neither mmap-fixed-overlap-rv nor -la injected"
    rc=2
fi
echo "mmap-fixed-overlap exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
