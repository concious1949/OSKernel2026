#!/bin/sh
# Diagnostic v11: Better output capture
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== Starting server ==="
./simple_llm_server 8080 &
sleep 1

echo "=== Running factorial test ==="
./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_out 2>&1
RC=$?

echo "=== exit=$RC ==="
echo "=== size=$(wc -c < /tmp/cagent_out) ==="

echo "=== OUTPUT (busybox cat) ==="
./busybox cat /tmp/cagent_out 2>&1
echo "=== END ==="

echo "=== CHECK ==="
./busybox grep -q '3628800' /tmp/cagent_out && echo "FOUND 3628800" || echo "NOT FOUND 3628800"

# Hex dump first 256 bytes
echo "=== FIRST 256 BYTES HEX ==="
./busybox hexdump -n 256 /tmp/cagent_out 2>/dev/null || ./busybox od -N 256 /tmp/cagent_out 2>/dev/null || echo "(no hexdump)"

# Check for common strings
echo "=== CHECKING FOR LINES ==="
./busybox grep -c 'Lightweight\|Tool\|Result\|Step\|Error\|Failed' /tmp/cagent_out 2>/dev/null || echo "grep failed"

kill %1 2>/dev/null
rm -f /tmp/cagent_out
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
