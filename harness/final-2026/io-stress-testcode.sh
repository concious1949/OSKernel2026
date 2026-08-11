#!/bin/sh

# C245 focused high-volume I/O + exec-loop guest group script. No `set -e`.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/bin/io-stress-la
rc=$?
echo "io-stress exit=$rc"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
