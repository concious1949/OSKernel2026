#!/bin/bash
# Diagnostic v8: Original script, but save output files
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

./simple_llm_server 8080 &
SERVER_PID=$!
TEST_PIDS=()
sleep 1

run_test() {
    local test_name=$1
    local prompt=$2
    local validation=$3
    local timeout=${4:-30}

    local start_time=$(date +%s%3N 2>/dev/null || echo 0)
    local output_file="/tmp/cagent_${test_name}_diag"

    timeout ${timeout}s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
        "$prompt" > "$output_file" 2>&1
    local exit_code=$?

    local end_time=$(date +%s%3N 2>/dev/null || echo 0)
    local duration=$((end_time - start_time))

    local success=0
    if [ $exit_code -eq 0 ] && eval "$validation" < "$output_file"; then
        success=1
    fi

    if [ $success -eq 1 ]; then
        echo "testcase cagent ${test_name} pass ${duration}"
    else
        echo "testcase cagent ${test_name} reject ${duration}"
        echo "=== DIAG ${test_name} exit=${exit_code} size=$(wc -c < "$output_file") ==="
        echo "=== DIAG ${test_name} OUTPUT ==="
        cat "$output_file" 2>/dev/null
        echo "=== DIAG ${test_name} END ==="
    fi

    # DON'T delete - keep for later inspection
    # rm -f "$output_file"
}

# Test 1 only - run synchronously
run_test "factorial" \
    "Calculate factorial of 10 using bash" \
    "grep -q '3628800'" \
    20

echo "=== DIAG: /tmp contents ==="
ls -la /tmp/ 2>/dev/null

kill $SERVER_PID 2>/dev/null
rm -f /tmp/cagent_*_diag
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
