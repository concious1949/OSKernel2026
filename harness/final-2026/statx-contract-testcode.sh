#!/bin/sh

# statx semantics focused contract guest group.

echo '#### OS COMP TEST GROUP START buildstorm ####'
/glibc/statx-contract-la
echo "statx-contract exit=$?"
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
