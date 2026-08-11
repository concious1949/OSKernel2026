#!/bin/bash
# Diagnostic: run only CAgent test 1 (factorial) and preserve all output
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

# Start simple_llm_server
./simple_llm_server 8080 &
SERVER_PID=$!
sleep 1

echo "=== DIAG: Starting test 1 (factorial) ==="

START_TIME=$(date +%s%3N 2>/dev/null || echo 0)
OUTPUT_FILE="/tmp/cagent_factorial_diag"

# Run the agent
timeout 20s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > "$OUTPUT_FILE" 2>&1
EXIT_CODE=$?

END_TIME=$(date +%s%3N 2>/dev/null || echo 0)
DURATION=$((END_TIME - START_TIME))

echo "=== DIAG: exit_code=$EXIT_CODE duration=${DURATION}ms ==="
echo "=== DIAG: OUTPUT FILE CONTENTS ==="
cat "$OUTPUT_FILE"
echo "=== DIAG: END OUTPUT ==="

# Also check what's in /tmp
echo "=== DIAG: ls -la /tmp/ ==="
ls -la /tmp/ 2>/dev/null || echo "ls failed"

# Validate
if grep -q '3628800' "$OUTPUT_FILE"; then
    echo "testcase cagent factorial pass ${DURATION}"
else
    echo "testcase cagent factorial reject ${DURATION}"
    echo "=== DIAG: grep for '3628800' FAILED ==="
    echo "=== DIAG: grep for 'Error' in output ==="
    grep -i 'error\|fail\|popen\|SIG\|panic' "$OUTPUT_FILE" || echo "(no error lines found)"
fi

# Cleanup
kill $SERVER_PID 2>/dev/null
rm -f "$OUTPUT_FILE"

./busybox echo "#### OS COMP TEST GROUP END cagent ####"
