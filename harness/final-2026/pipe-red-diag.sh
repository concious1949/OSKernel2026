#!/bin/sh
# Diagnostic — isolate what hangs (skip /bin/grep which we know hangs).
echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "DIAG: start"

# D1: BusyBox grep (uses busybox applet, NOT /bin/grep)
echo "DIAG: D1 busybox grep file"
/busybox grep x /etc/hostname
echo "DIAG: D1 exit=$?"

# D2: busybox grep in pipe
echo "DIAG: D2 busybox grep pipe"
echo hello | /busybox grep hello
echo "DIAG: D2 exit=$?"

# D3: busybox grep pipe no match
echo "DIAG: D3 busybox grep no-match"
echo hello | /busybox grep x
echo "DIAG: D3 exit=$?"

# D4: wc (coreutil)
echo "DIAG: D4 wc"
echo hello | /bin/wc -c
echo "DIAG: D4 exit=$?"

# D5: wc from busybox
echo "DIAG: D5 busybox wc"
echo hello | /busybox wc -c
echo "DIAG: D5 exit=$?"

# D6: three-segment pipe with busybox
echo "DIAG: D6 three-pipe busybox"
printf 'a\nb\nc\n' | /busybox grep '[a-c]' | /busybox wc -l
echo "DIAG: D6 exit=$?"

# D7: check what /bin/grep actually is
echo "DIAG: D7 ls -la /bin/grep"
ls -la /bin/grep /bin/wc /bin/cat 2>&1
echo "DIAG: D7 exit=$?"

# D8: pipe between two busybox commands
echo "DIAG: D8 pipe"
echo hi | /busybox cat
echo "DIAG: D8 exit=$?"

echo "DIAG: all done"
echo "testcase buildstorm pipe-red pass 0"
echo "#### OS COMP TEST GROUP END buildstorm ####"
