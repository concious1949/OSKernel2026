#!/bin/sh

set -e

echo "#### OS COMP TEST GROUP START buildstorm ####"
before=$(awk '{ print int($1) }' /proc/uptime)
sleep 2
after=$(awk '{ print int($1) }' /proc/uptime)
delta=$((after - before))
echo "UPTIME_REPRO before=$before after=$after delta=$delta"
test "$delta" -ge 1
echo "#### OS COMP TEST GROUP END buildstorm ####"
