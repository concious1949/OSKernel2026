#!/bin/bash
# Minimal: run popen-test, then run simple agent test
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== TEST 1: popen-test ==="
./popen-test-la "echo 3628800" > /tmp/popen-out.txt 2>&1
echo "popen-test exit: $?"
echo "--- popen-test output ---"
cat /tmp/popen-out.txt
echo "--- end ---"

echo ""
echo "=== TEST 2: simple_llm_server + agent_lite ==="
./simple_llm_server 8080 &
sleep 1

./popen-test-la "echo SERVER_READY" > /tmp/srv-check.txt 2>&1
echo "server area check: $(cat /tmp/srv-check.txt)"

echo "Running agent_lite (synced, no timeout)..."
./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/agent-out.txt 2>&1 &
AGENT_PID=$!

# Wait with a watchdog
for i in $(seq 1 15); do
    sleep 1
    if ! kill -0 $AGENT_PID 2>/dev/null; then
        wait $AGENT_PID
        echo "agent_lite exited with: $?"
        break
    fi
    echo "  still waiting... ($i sec)"
done

if kill -0 $AGENT_PID 2>/dev/null; then
    echo "agent_lite still running after 15s, killing"
    kill $AGENT_PID 2>/dev/null || true
fi

echo "--- agent_lite output ---"
cat /tmp/agent-out.txt 2>/dev/null || echo "(empty file)"
echo "--- end ---"

kill %1 2>/dev/null || true

./busybox echo "#### OS COMP TEST GROUP END cagent ####"
