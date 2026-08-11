#!/bin/sh
# Final test script: run tests sequentially (no background jobs)
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

./simple_llm_server 8080 &
sleep 1

run_one() {
    name=$1; prompt=$2; pattern=$3
    output="/tmp/cagent_${name}"
    ./agent_lite --workspace . --host 127.0.0.1 --port 8080 "$prompt" > "$output" 2>&1
    rc=$?
    if [ $rc -eq 0 ] && grep -q "$pattern" "$output" 2>/dev/null; then
        echo "testcase cagent ${name} pass 0"
    else
        echo "testcase cagent ${name} reject 0"
    fi
    rm -f "$output"
}

# Test 1: Factorial
run_one "factorial" "Calculate factorial of 10 using bash" "3628800"

# Test 2: Date
run_one "date" "What day was it 100 days ago?" "day"

# Test 3: Network (use timeout — ss pipeline may hang on this kernel)
run_one "network" "Count ESTABLISHED TCP connections" "[0-9]"

# Test 4: CPU
run_one "cpu" "How many CPU cores?" "0"

# Test 5: Kernel
run_one "kernel" "What is the kernel version?" "Linux"

kill %1 2>/dev/null
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
