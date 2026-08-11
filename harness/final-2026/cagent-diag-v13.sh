#!/bin/sh
# Diagnostic v13: Correct BusyBox timeout syntax
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== Starting server ==="
./simple_llm_server 8080 &
sleep 1

echo "=== Running factorial test ==="
# BusyBox timeout: timeout SECS PROG (NO -t flag!)
./busybox timeout 20 ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_out 2>&1
RC=$?

echo "=== exit=$RC size=$(wc -c < /tmp/cagent_out) ==="
echo "=== OUTPUT ==="
cat /tmp/cagent_out 2>/dev/null
echo "=== END OUTPUT ==="

echo "=== CHECK ==="
./busybox grep -q '3628800' /tmp/cagent_out && echo "FOUND 3628800" || echo "NOT FOUND 3628800"
./busybox grep -c 'Error\|Failed\|Connection\|Socket' /tmp/cagent_out 2>/dev/null && echo "(errors)" || echo "(no errors)"

kill %1 2>/dev/null
rm -f /tmp/cagent_out
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
