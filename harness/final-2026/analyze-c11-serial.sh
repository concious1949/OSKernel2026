#!/usr/bin/env bash
# Summarize a C11 diagnostic serial log: probe lines, anomalies, and the
# libcore archive corruption signature.
# Usage: analyze-c11-serial.sh <serial.log>
set -u
LOG="$1"
echo "=== C11 probe/anomaly summary ==="
echo "-- anomalies (always printed) --"
grep -n "C11V\|C11F.*MISMATCH\|C11H" "$LOG" | head -60
echo "-- tagged-process syscall records (first 20 each) --"
grep -n "C11K" "$LOG" | head -20
echo "-- exec tags --"
grep -n "C11A" "$LOG" | head -10
echo "-- archive corruption --"
grep -n "st_name\|could not compile" "$LOG" | head -5
echo "-- buildstorm markers --"
grep -n "BUILDSTORM" "$LOG" | head -12
echo "-- count lines --"
wc -l "$LOG"
echo "-- tail --"
tail -6 "$LOG"
