#!/bin/bash
# Diagnostic v5: use timeout (like the original), preserve output files
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

./simple_llm_server 8080 &
SERVER_PID=$!
sleep 1

echo "=== DIAG: Running agent_lite for factorial WITH timeout ==="
timeout 20s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_factorial_diag 2>&1
EXIT_CODE=$?

echo "=== DIAG: exit_code=$EXIT_CODE ==="
echo "=== DIAG: OUTPUT ==="
cat /tmp/cagent_factorial_diag
echo "=== DIAG: END OUTPUT ==="

if grep -q '3628800' /tmp/cagent_factorial_diag; then
    echo "testcase cagent factorial pass 0"
else
    echo "testcase cagent factorial reject 0"
    echo "=== DIAG: grep for 3628800 FAILED ==="
fi

rm -f /tmp/cagent_factorial_diag
kill $SERVER_PID 2>/dev/null

./busybox echo "#### OS COMP TEST GROUP END cagent ####"
