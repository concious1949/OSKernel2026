#!/bin/sh

echo '#### OS COMP TEST GROUP START loader-repro-glibc ####'

if date +%s >/tmp/loader-repro.out 2>/tmp/loader-repro.err; then
    IFS= read -r value < /tmp/loader-repro.out
    echo "LOADER_REPRO status=OK value=$value"
else
    rc=$?
    echo "LOADER_REPRO status=FAIL rc=$rc"
fi

echo '#### OS COMP TEST GROUP END loader-repro-glibc ####'
exit 0
