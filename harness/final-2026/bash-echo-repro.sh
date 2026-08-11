#!/bin/bash
# Minimal diagnostic: exercises #!/bin/bash → PT_INTERP → ld.so → Bash.
# Uses ONLY Bash builtins — no external commands, no shared-library calls
# beyond what Bash itself needs to start.
echo '#### OS COMP TEST GROUP START bash-echo-diag ####'
echo 'BASH_ECHO status=OK'
echo '#### OS COMP TEST GROUP END bash-echo-diag ####'
exit 0
