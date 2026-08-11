#!/bin/bash
# Minimal diagnostic: run ONE test synchronously, no timeout, no background jobs
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== DIAG: Starting simple_llm_server ==="
./simple_llm_server 8080 &
SERVER_PID=$!
sleep 1
echo "=== DIAG: Server PID=$SERVER_PID ==="

echo "=== DIAG: Running agent_lite for factorial ==="
echo "=== DIAG: Command: ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \"Calculate factorial of 10 using bash\" ==="

# Run agent_lite WITHOUT timeout, capture ALL output
./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_factorial_v2 2>&1
EXIT_CODE=$?

echo "=== DIAG: agent_lite exit_code=$EXIT_CODE ==="
echo "=== DIAG: OUTPUT FILE CONTENTS ==="
cat /tmp/cagent_factorial_v2
echo "=== DIAG: END OUTPUT ==="

echo "=== DIAG: ls -la /tmp/ ==="
ls -la /tmp/ 2>/dev/null

# Validate
if grep -q '3628800' /tmp/cagent_factorial_v2; then
    echo "testcase cagent factorial pass 0"
else
    echo "testcase cagent factorial reject 0"
fi

rm -f /tmp/cagent_factorial_v2
kill $SERVER_PID 2>/dev/null

./busybox echo "#### OS COMP TEST GROUP END cagent ####"
