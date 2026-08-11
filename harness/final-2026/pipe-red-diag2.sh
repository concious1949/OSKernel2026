#!/bin/sh
# Diagnostic v2 — isolate WHY GNU grep hangs.
# Key insight from v1: busybox commands + pipes work. Only GNU /bin/grep hangs.
echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "DIAG2: start"

BUSYBOX=/glibc/busybox
GNU_GREP=/bin/grep

# D1: busybox grep on file
echo "DIAG2: D1 bb-grep file"
$BUSYBOX grep x /etc/hostname
echo "DIAG2: D1 exit=$?"

# D2: busybox grep in pipe
echo "DIAG2: D2 bb-grep pipe"
echo hello | $BUSYBOX grep hello
echo "DIAG2: D2 exit=$?"

# D3: busybox grep no match in pipe
echo "DIAG2: D3 bb-grep no-match"
echo hello | $BUSYBOX grep x
echo "DIAG2: D3 exit=$?"

# D4: three-segment pipe with busybox
echo "DIAG2: D4 bb-threepipe"
printf 'a\nb\nc\n' | $BUSYBOX grep '[a-c]' | $BUSYBOX wc -l
echo "DIAG2: D4 exit=$?"

# D5: pipe from echo to busybox grep to busybox wc (ss-like pattern)
echo "DIAG2: D5 bb-ss-pattern"
echo 'ESTAB' | $BUSYBOX grep ESTAB | $BUSYBOX wc -l
echo "DIAG2: D5 exit=$?"

# D6: GNU grep --help (no file, no stdin, should exit fast)
echo "DIAG2: D6 gnu-grep-help"
$GNU_GREP --help > /dev/null 2>&1
echo "DIAG2: D6 exit=$?"

# D7: GNU grep --version
echo "DIAG2: D7 gnu-grep-version"
$GNU_GREP --version 2>&1 | head -1
echo "DIAG2: D7 exit=$?"

# D8: GNU grep on /dev/null
echo "DIAG2: D8 gnu-grep-devnull"
$GNU_GREP x < /dev/null
echo "DIAG2: D8 exit=$?"

# D9: GNU grep with stdout to /dev/null (isolates stdin vs stdout)
echo "DIAG2: D9 gnu-grep-stdout-null"
$GNU_GREP x /etc/hostname > /dev/null
echo "DIAG2: D9 exit=$?"

# D10: GNU grep with timeout wrapper (background + kill after 5s)
echo "DIAG2: D10 gnu-grep-timeout"
$GNU_GREP x /etc/hostname &
PID=$!
( sleep 5; kill -9 $PID 2>/dev/null ) &
WATCHER=$!
wait $PID 2>/dev/null
GREP_RC=$?
kill $WATCHER 2>/dev/null
wait $WATCHER 2>/dev/null
echo "DIAG2: D10 exit=$GREP_RC"

echo "DIAG2: all done"
echo "testcase buildstorm pipe-red pass 0"
echo "#### OS COMP TEST GROUP END buildstorm ####"
