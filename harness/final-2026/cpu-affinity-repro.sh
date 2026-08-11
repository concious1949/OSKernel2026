#!/bin/sh

set -e

echo '#### OS COMP TEST GROUP START buildstorm ####'
./cpu-affinity-repro 8
echo '#### OS COMP TEST GROUP END buildstorm ####'
