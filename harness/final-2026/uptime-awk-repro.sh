#!/bin/sh

set -e

echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "UPTIME_AWK phase=before-awk"
awk '{ print $1 }' /proc/uptime
echo "UPTIME_AWK phase=after-awk"
echo "#### OS COMP TEST GROUP END buildstorm ####"
