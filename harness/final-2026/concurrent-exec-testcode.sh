#!/bin/sh

# C246 focused concurrent-exec guest group script. No `set -e`.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/bin/concurrent-exec-la
rc=$?
echo "concurrent-exec exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
