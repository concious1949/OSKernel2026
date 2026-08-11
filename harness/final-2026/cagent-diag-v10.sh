#!/bin/sh
# Diagnostic v10: Use BusyBox shell to avoid bash malloc issues
# Run ONE test, preserve output
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== Starting server ==="
./simple_llm_server 8080 &
SERVER_PID=$!
sleep 1

echo "=== Running factorial test ==="
./busybox timeout -t 20 ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_out 2>&1
RC=$?

echo "=== exit_code=$RC ==="
echo "=== size=$(wc -c < /tmp/cagent_out 2>/dev/null) ==="
echo "=== OUTPUT START ==="
cat /tmp/cagent_out 2>/dev/null
echo "=== OUTPUT END ==="

grep -q '3628800' /tmp/cagent_out 2>/dev/null && echo "FOUND 3628800" || echo "NOT FOUND 3628800"

./busybox kill $SERVER_PID 2>/dev/null
rm -f /tmp/cagent_out
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
