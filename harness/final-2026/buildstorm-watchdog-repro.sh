#!/bin/sh

set -eu

echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "BUILDSTORM_WATCHDOG phase=before-long-child"
sleep 65
echo "BUILDSTORM_WATCHDOG phase=after-long-child"
echo "#### OS COMP TEST GROUP END buildstorm ####"
