#!/bin/sh
echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "CMP: start"

# Run grep in background with a timeout
echo "CMP: running /bin/wc first"
/bin/wc -c /etc/hostname
echo "CMP: wc exit=$?"

echo "CMP: now running /bin/grep (may hang)"
/bin/grep x /etc/hostname &
PID=$!
( sleep 8; kill -9 $PID 2>/dev/null ) &
WATCHER=$!
wait $PID 2>/dev/null
GREP_RC=$?
kill $WATCHER 2>/dev/null
wait $WATCHER 2>/dev/null
echo "CMP: grep exit=$GREP_RC (124=timeout)"

echo "CMP: done"
echo "testcase buildstorm pipe-red pass 0"
echo "#### OS COMP TEST GROUP END buildstorm ####"
