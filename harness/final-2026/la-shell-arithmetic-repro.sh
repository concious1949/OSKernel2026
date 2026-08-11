#!/bin/sh
# Diagnostic for the LoongArch shell used by the public-contract smoke image.

echo "#### OS COMP TEST GROUP START cagent-glibc ####"
echo "LA_SHELL_STEP name=assignment-before"
factorial=1
i=1
echo "LA_SHELL_STEP name=assignment-after factorial=$factorial i=$i"

echo "LA_SHELL_STEP name=test-before"
test "$i" -le 10
echo "LA_SHELL_STEP name=test-after status=$?"

echo "LA_SHELL_STEP name=arithmetic-before"
factorial=$((factorial * i))
i=$((i + 1))
echo "LA_SHELL_STEP name=arithmetic-after factorial=$factorial i=$i"

echo "LA_SHELL_STEP name=busybox-expr-before"
factorial=$(busybox expr "$factorial" \* "$i")
i=$(busybox expr "$i" + 1)
echo "LA_SHELL_STEP name=busybox-expr-after factorial=$factorial i=$i"

echo "#### OS COMP TEST GROUP END cagent-glibc ####"
