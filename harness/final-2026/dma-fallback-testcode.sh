#!/bin/sh

# C9 forced-fallback virtio-blk contract guest group script. No `set -e`: a
# red (exit 1) must still print the group END so the guest shuts down
# cleanly and the host can capture the FAIL markers. Runs whichever arch
# binary was injected. DBG markers around the exec localize a hang to the
# stat / execve / binary-startup stage.

echo '#### OS COMP TEST GROUP START buildstorm ####'
if [ -x /glibc/dma-fallback-rv ]; then
    echo "DBG: before exec dma-fallback-rv"
    /glibc/dma-fallback-rv
    rc=$?
    echo "DBG: after exec rc=$rc"
elif [ -x /glibc/dma-fallback-la ]; then
    echo "DBG: before exec dma-fallback-la"
    /glibc/dma-fallback-la
    rc=$?
    echo "DBG: after exec rc=$rc"
else
    echo "DMAFB setup=NOBIN detail=neither dma-fallback-rv nor dma-fallback-la injected"
    rc=2
fi
echo "dma-fallback exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
