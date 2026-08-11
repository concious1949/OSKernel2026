#!/bin/sh
# v14: Pipe through cat to force line buffering on agent stdout
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== Starting server ==="
./simple_llm_server 8080 &
sleep 1

echo "=== Running factorial test ==="
# Pipe through cat for line buffering; timeout kills if stuck
./busybox timeout 20 sh -c './agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" 2>&1 | cat > /tmp/cagent_out'
RC=$?

echo "=== exit=$RC size=$(wc -c < /tmp/cagent_out) ==="
echo "=== OUTPUT ==="
./busybox cat /tmp/cagent_out 2>/dev/null
echo "=== END OUTPUT ==="

echo "=== CHECK ==="
./busybox grep -q '3628800' /tmp/cagent_out && echo "FOUND 3628800" || echo "NOT FOUND 3628800"

kill %1 2>/dev/null
rm -f /tmp/cagent_out
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
