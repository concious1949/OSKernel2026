#!/bin/sh
echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "TEST: start"

echo "TEST: /bin/wc on file"
/bin/wc -c /etc/hostname
echo "TEST: wc exit=$?"

echo "TEST: /bin/cat on file"
/bin/cat /etc/hostname
echo "TEST: cat exit=$?"

echo "TEST: /glibc/busybox grep (static)"
/glibc/busybox grep x /etc/hostname
echo "TEST: bb-grep exit=$?"

echo "TEST: /bin/grep (dynamic)"
/bin/grep x /etc/hostname
echo "TEST: grep exit=$?"

echo "TEST: done"
echo "testcase buildstorm pipe-red pass 0"
echo "#### OS COMP TEST GROUP END buildstorm ####"
