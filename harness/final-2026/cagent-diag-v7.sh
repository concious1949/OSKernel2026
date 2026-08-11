#!/bin/bash
# Diagnostic v7: ONE test, BACKGROUND (like baseline), with timeout
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

./simple_llm_server 8080 &
sleep 1

echo "=== DIAG: Starting factorial test IN BACKGROUND ==="
timeout 20s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_factorial_diag 2>&1 &
APID=$!

# Wait up to 25 seconds
for i in $(seq 1 25); do
    if ! kill -0 $APID 2>/dev/null; then
        wait $APID
        echo "=== DIAG: agent_lite exited with $? at ${i}s ==="
        break
    fi
    sleep 1
done
if kill -0 $APID 2>/dev/null; then
    echo "=== DIAG: agent_lite still running, killing ==="
    kill $APID 2>/dev/null || true
fi

echo "=== DIAG: file size=$(wc -c < /tmp/cagent_factorial_diag 2>/dev/null || echo 0) ==="
echo "=== DIAG: OUTPUT START ==="
cat /tmp/cagent_factorial_diag 2>/dev/null || echo "(empty)"
echo "=== DIAG: OUTPUT END ==="
grep -q '3628800' /tmp/cagent_factorial_diag 2>/dev/null && echo "FOUND 3628800" || echo "NOT FOUND"

kill %1 2>/dev/null || true
rm -f /tmp/cagent_factorial_diag
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
