#!/bin/sh

set -e

ROOT=/tmp/ramfs-readdir-repro
rm -rf "$ROOT"
mkdir -p "$ROOT"

echo "#### OS COMP TEST GROUP START final-ramfs-readdir ####"
touch "$ROOT/a" "$ROOT/b" "$ROOT/c"
test -f "$ROOT/a"
test -f "$ROOT/b"
test -f "$ROOT/c"
count=$(ls -1 "$ROOT" | wc -l)
echo "RAMFS_READDIR count=$count"
test "$count" = 3
echo "#### OS COMP TEST GROUP END final-ramfs-readdir ####"
