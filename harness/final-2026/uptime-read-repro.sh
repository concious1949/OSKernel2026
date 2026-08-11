#!/bin/sh

set -e

echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "UPTIME_READ phase=before-cat"
cat /proc/uptime
echo "UPTIME_READ phase=after-cat"
echo "#### OS COMP TEST GROUP END buildstorm ####"
