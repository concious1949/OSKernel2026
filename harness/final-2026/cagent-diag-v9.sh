#!/bin/bash
# Diagnostic v9: TWO concurrent tests (mimics baseline concurrency)
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

./simple_llm_server 8080 &
sleep 1

echo "=== DIAG: Starting TWO concurrent factorial tests ==="
timeout 20s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_f1 2>&1 &
P1=$!
timeout 20s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_f2 2>&1 &
P2=$!

echo "=== DIAG: Waiting for both... ==="
wait $P1 $P2
echo "=== DIAG: f1 exit=$? ==="
echo "=== DIAG: f1 size=$(wc -c < /tmp/cagent_f1 2>/dev/null || echo 0) ==="
echo "=== DIAG: f1 OUTPUT ==="
cat /tmp/cagent_f1 2>/dev/null || echo "(empty)"
echo "=== DIAG: f1 END ==="
echo "=== DIAG: f2 size=$(wc -c < /tmp/cagent_f2 2>/dev/null || echo 0) ==="
echo "=== DIAG: f2 OUTPUT ==="
cat /tmp/cagent_f2 2>/dev/null || echo "(empty)"
echo "=== DIAG: f2 END ==="

grep -q '3628800' /tmp/cagent_f1 2>/dev/null && echo "f1: FOUND 3628800" || echo "f1: NOT FOUND"
grep -q '3628800' /tmp/cagent_f2 2>/dev/null && echo "f2: FOUND 3628800" || echo "f2: NOT FOUND"

kill %1 2>/dev/null || true
rm -f /tmp/cagent_f1 /tmp/cagent_f2
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
