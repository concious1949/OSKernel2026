#!/bin/bash

# C13 empty-cagent control script: same marker shape as the official local
# cagent script (START/END cagent-glibc), ZERO workload.  Isolates the
# group-transition teardown (kill_all_tasks + purge) from the CAgent
# workload itself in the three-variant repro.

./busybox echo "#### OS COMP TEST GROUP START cagent-glibc ####"
./busybox echo "#### OS COMP TEST GROUP END cagent-glibc ####"
exit 0
