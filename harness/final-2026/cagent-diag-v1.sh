#!/bin/bash
# Diagnostic version of cagent_testcode.sh
# ONLY runs tests 1-5, preserves output files for diagnosis
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

# Start simple_llm_server
./simple_llm_server 8080 &
SERVER_PID=$!
sleep 1

# Function to run a test with timing (DIAGNOSTIC: preserves output)
run_test_diag() {
    local test_name=$1
    local prompt=$2
    local validation=$3
    local timeout=${4:-30}

    local start_time=$(date +%s%3N 2>/dev/null || echo 0)
    local output_file="/tmp/cagent_${test_name}_diag"

    echo "=== DIAG test=$test_name START ==="
    echo "=== DIAG prompt=$prompt ==="

    # Run with timeout
    timeout ${timeout}s ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
        "$prompt" > "$output_file" 2>&1
    local exit_code=$?

    local end_time=$(date +%s%3N 2>/dev/null || echo 0)
    local duration=$((end_time - start_time))

    echo "=== DIAG test=$test_name exit_code=$exit_code duration=${duration}ms ==="
    echo "=== DIAG test=$test_name OUTPUT START ==="
    cat "$output_file"
    echo "=== DIAG test=$test_name OUTPUT END ==="

    # Check result
    local success=0
    if [ $exit_code -eq 0 ] && eval "$validation" < "$output_file"; then
        success=1
    fi

    if [ $success -eq 1 ]; then
        echo "testcase cagent ${test_name} pass ${duration}"
    else
        echo "testcase cagent ${test_name} reject ${duration}"
        echo "=== DIAG test=$test_name VALIDATION FAILED ==="
        echo "=== DIAG validation command: $validation ==="
    fi

    rm -f "$output_file"
}

# Test 1: Factorial calculation
run_test_diag "factorial" \
    "Calculate factorial of 10 using bash" \
    "grep -q '3628800'" \
    20 &
TEST_PID1=$!

# Test 2: Date calculation
run_test_diag "date" \
    "What day was it 100 days ago?" \
    "grep -qE '(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)'" \
    20 &
TEST_PID2=$!

# Test 3: Network connections
run_test_diag "network" \
    "Count ESTABLISHED TCP connections" \
    "grep -qE '[0-9]+'" \
    25 &
TEST_PID3=$!

# Test 4: CPU cores
run_test_diag "cpu" \
    "How many CPU cores?" \
    "grep -qE '[0-9]+'" \
    20 &
TEST_PID4=$!

# Test 5: Kernel version
run_test_diag "kernel" \
    "What is the kernel version?" \
    "grep -qE '[0-9]+\.[0-9]+'" \
    20 &
TEST_PID5=$!

# Wait for all tests
wait $TEST_PID1 $TEST_PID2 $TEST_PID3 $TEST_PID4 $TEST_PID5

# Cleanup server
kill $SERVER_PID 2>/dev/null

# Also check /tmp for any leftover files
echo "=== DIAG: ls -la /tmp/ ==="
ls -la /tmp/ 2>/dev/null || echo "ls /tmp failed"

./busybox echo "#### OS COMP TEST GROUP END cagent ####"
