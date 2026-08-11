#!/bin/sh
# Focused regression for lwext4's nested mount-lock path.

ROOT=/ext4-lock-reentrancy
SHORT_TARGET=target
LONG_TARGET=abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-0123456789

rm -rf "$ROOT"
mkdir -p "$ROOT"

echo "#### OS COMP TEST GROUP START ext4-lock ####"

echo "EXT4_LOCK_REPRO stage=create-target-start"
printf '%s\n' short > "$ROOT/$SHORT_TARGET"
echo "EXT4_LOCK_REPRO stage=create-target-done"
echo "EXT4_LOCK_REPRO stage=short-symlink-start"
ln -s "$SHORT_TARGET" "$ROOT/short-link" || exit 1
echo "EXT4_LOCK_REPRO stage=short-symlink-done"
echo "EXT4_LOCK_REPRO stage=short-readlink-start"
short_value=$(readlink "$ROOT/short-link") || exit 1
echo "EXT4_LOCK_REPRO stage=short-readlink-done"
echo "EXT4_LOCK_REPRO kind=short value=$short_value"
test "$short_value" = "$SHORT_TARGET" || exit 1

echo "EXT4_LOCK_REPRO stage=long-symlink-start"
ln -s "$LONG_TARGET" "$ROOT/long-link" || exit 1
echo "EXT4_LOCK_REPRO stage=long-symlink-done"
echo "EXT4_LOCK_REPRO stage=long-readlink-start"
long_value=$(readlink "$ROOT/long-link") || exit 1
echo "EXT4_LOCK_REPRO stage=long-readlink-done"
echo "EXT4_LOCK_REPRO kind=long length=${#long_value}"
test "$long_value" = "$LONG_TARGET" || exit 1

echo "EXT4_LOCK_REPRO result=PASS"
echo "#### OS COMP TEST GROUP END ext4-lock ####"
