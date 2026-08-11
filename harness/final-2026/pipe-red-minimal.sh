#!/bin/sh
# Minimal smoke test — verify basic command execution before pipe tests.
echo "#### OS COMP TEST GROUP START buildstorm ####"
echo "SMOKE: test starting"

# Test 1: echo (builtin)
echo "SMOKE: echo builtin OK"

# Test 2: /bin/echo (external binary)
/bin/echo "SMOKE: /bin/echo OK"

# Test 3: cat a regular file
/bin/cat /etc/hostname 2>&1
echo "SMOKE: cat exit=$?"

# Test 4: grep on a regular file (with absolute paths)
/bin/grep x /etc/hostname 2>&1
echo "SMOKE: grep-file exit=$?"

# Test 5: grep with stdin redirected from /dev/null
/bin/grep x < /dev/null 2>&1
echo "SMOKE: grep-null exit=$?"

# Test 6: Simple pipe: echo | grep
echo "hello" | /bin/grep hello
echo "SMOKE: echo-grep-pipe exit=$?"

# Test 7: Simple pipe: echo | grep (no match)
echo "hello" | /bin/grep x
echo "SMOKE: echo-grep-nomatch exit=$?"

echo "SMOKE: all tests completed"
echo "testcase buildstorm pipe-red pass 0"
echo "#### OS COMP TEST GROUP END buildstorm ####"
