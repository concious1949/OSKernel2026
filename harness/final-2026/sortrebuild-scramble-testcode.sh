#!/bin/sh

# C14b sort_rebuild-scramble repro guest group script. No `set -e`: a red
# (exit 1) must still print the group END so the guest shuts down cleanly
# and the host can capture the FAIL markers. DBG markers around the exec
# localize a hang to the stat / execve / binary-startup stage.

echo '#### OS COMP TEST GROUP START buildstorm ####'
if [ -x /glibc/sortrebuild-scramble-rv ]; then
    echo "DBG: before exec sortrebuild-scramble-rv"
    /glibc/sortrebuild-scramble-rv
    rc=$?
    echo "DBG: after exec rc=$rc"
elif [ -x /glibc/sortrebuild-scramble-la ]; then
    echo "DBG: before exec sortrebuild-scramble-la"
    /glibc/sortrebuild-scramble-la
    rc=$?
    echo "DBG: after exec rc=$rc"
else
    echo "SRSB setup=NOBIN detail=neither sortrebuild-scramble-rv nor -la injected"
    rc=2
fi
echo "sortrebuild-scramble exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
