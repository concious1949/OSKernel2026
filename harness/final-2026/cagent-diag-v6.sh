#!/bin/bash
# Diagnostic v6: ONE test, with timeout, save output, DON'T delete
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

./simple_llm_server 8080 &
sleep 1

echo "=== DIAG: Running factorial test ==="
timeout 20s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_factorial_diag 2>&1
RC=$?
echo "=== DIAG: exit_code=$RC ==="
echo "=== DIAG: file size=$(wc -c < /tmp/cagent_factorial_diag) ==="
echo "=== DIAG: OUTPUT START ==="
cat /tmp/cagent_factorial_diag 2>/dev/null || echo "(cat failed)"
echo "=== DIAG: OUTPUT END ==="
echo "=== DIAG: grep test ==="
grep -q '3628800' /tmp/cagent_factorial_diag && echo "FOUND 3628800" || echo "NOT FOUND 3628800"
grep -i 'error\|fail' /tmp/cagent_factorial_diag && echo "(errors found)" || echo "(no errors)"

kill %1 2>/dev/null || true
rm -f /tmp/cagent_factorial_diag
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
