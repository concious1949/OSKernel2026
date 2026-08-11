#!/bin/sh
# Public-contract smoke test for final-2026 CAgent.
# This is not the unpublished official script or judge.

# The LoongArch guest shell applies `set -e` to a normal false `while`
# condition.  Use explicit assertions so the same smoke runs on both images.

ROOT=/tmp/cagent-smoke
rm -rf "$ROOT"
mkdir -p "$ROOT"

echo "#### OS COMP TEST GROUP START cagent-glibc ####"

factorial=1
i=1
while [ "$i" -le 10 ]; do
    factorial=$((factorial * i))
    i=$((i + 1))
done
echo "CAGENT_SMOKE name=factorial value=$factorial"
test "$factorial" = 3628800 || exit 1

now_epoch=$(date +%s)
past_epoch=$(expr "$now_epoch" - 8640000)
weekday=$(date -d "@$past_epoch" +%A)
echo "CAGENT_SMOKE name=date value=$weekday"
test -n "$weekday" || exit 1

cpu_count=$(grep -c '^processor' /proc/cpuinfo)
echo "CAGENT_SMOKE name=cpu value=$cpu_count"
test "$cpu_count" -eq 8 || exit 1

kernel_version=$(uname -r)
echo "CAGENT_SMOKE name=kernel value=$kernel_version"
test -n "$kernel_version" || exit 1

tcp_count=$(busybox netstat -tn 2>/dev/null | awk 'NR > 2 { count++ } END { print count + 0 }')
echo "CAGENT_SMOKE name=network value=$tcp_count"

printf '%s\n' 'final-2026' > "$ROOT/created.txt"
test "$(cat "$ROOT/created.txt")" = 'final-2026' || exit 1
echo "CAGENT_SMOKE name=fs-create value=OK"

printf '%s\n' 1 2 3 4 5 > "$ROOT/numbers.txt"
sum=$(awk '{ total += $1 } END { print total }' "$ROOT/numbers.txt")
echo "CAGENT_SMOKE name=fs-readwrite value=$sum"
test "$sum" = 15 || exit 1

mkdir -p "$ROOT/directory"
touch "$ROOT/directory/a" "$ROOT/directory/b" "$ROOT/directory/c"
entry_count=$(ls -1 "$ROOT/directory" | wc -l)
echo "CAGENT_SMOKE name=fs-directory value=$entry_count"
test "$entry_count" -ge 3 || exit 1

usage=$(df -h / | tail -n 1)
echo "CAGENT_SMOKE name=fs-usage value=$usage"
test -n "$usage" || exit 1

script_count=$(find / -name '*.sh' 2>/dev/null | wc -l)
echo "CAGENT_SMOKE name=fs-search value=$script_count"
test "$script_count" -ge 1 || exit 1

echo "#### OS COMP TEST GROUP END cagent-glibc ####"
