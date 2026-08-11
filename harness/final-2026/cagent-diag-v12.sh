#!/bin/sh
# Diagnostic v12: Use hexdump/od to dump output
./busybox echo "#### OS COMP TEST GROUP START cagent ####"

echo "=== Starting server ==="
./simple_llm_server 8080 &
sleep 1

echo "=== Running factorial test ==="
./busybox timeout -t 20 ./agent_lite --workspace . --host 127.0.0.1 --port 8080 \
    "Calculate factorial of 10 using bash" > /tmp/cagent_out 2>&1
RC=$?

echo "=== exit=$RC size=$(wc -c < /tmp/cagent_out) ==="

# Dump each byte as hex to avoid cat issues
echo "=== HEXDUMP ==="
./busybox hexdump -C /tmp/cagent_out 2>/dev/null || ./busybox od -c /tmp/cagent_out 2>/dev/null || echo "(dump failed)"

# Try using dd to read
echo "=== DD OUTPUT ==="
./busybox dd if=/tmp/cagent_out bs=1 count=256 2>/dev/null || echo "(dd failed)"

# Try direct echo of first 10 lines
echo "=== HEAD ==="
./busybox head -n 10 /tmp/cagent_out 2>/dev/null || echo "(head failed)"

echo "=== CHECK ==="
./busybox grep -q '3628800' /tmp/cagent_out && echo "FOUND" || echo "NOT FOUND"
./busybox grep -c 'Error\|Failed\|Connection\|Socket' /tmp/cagent_out && echo "(errors)" || echo "(no errors)"

kill %1 2>/dev/null
rm -f /tmp/cagent_out
./busybox echo "#### OS COMP TEST GROUP END cagent ####"
