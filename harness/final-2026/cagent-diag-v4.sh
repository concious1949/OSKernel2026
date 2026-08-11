#!/bin/bash
# Test: popen-test, http-test, then agent_lite
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== TEST 1: popen-test ==="
./popen-test-la "echo HELLO_WORLD" 2>&1
echo "popen exit: $?"

echo ""
echo "=== TEST 2: http-test (start server first) ==="
./simple_llm_server 8080 &
sleep 1
./http-test-la 127.0.0.1 8080 "Calculate factorial of 10 using bash" 2>&1
echo "http-test exit: $?"

echo ""
echo "=== TEST 3: agent_lite with setbuf ==="
echo "Running agent_lite (with stdbuf attempt)..."
# Try to force line buffering by running under a pty-like setup
./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" 2>&1 | tee /tmp/agent-v4.txt &
APID=$!
for i in $(seq 1 10); do
    sleep 1
    if ! kill -0 $APID 2>/dev/null; then
        wait $APID
        echo "agent_lite done, exit: $?"
        break
    fi
    echo "  agent running... ($i sec, file size: $(wc -c < /tmp/agent-v4.txt 2>/dev/null || echo 0))"
done
if kill -0 $APID 2>/dev/null; then
    echo "agent_lite still running after 10s, killing"
    kill $APID 2>/dev/null || true
fi
echo "--- agent_lite output ---"
cat /tmp/agent-v4.txt 2>/dev/null || echo "(empty)"
echo "--- end ---"

kill %1 2>/dev/null || true
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
