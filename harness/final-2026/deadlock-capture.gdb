# C15 deadlock-holder capture gdb script v4 (LA focused timed-build freeze).
# v4: FULL register dump per thread (the virtio queue pointer is in $s0),
# plus the VirtIOQueue struct + rings via $s0 (offsets from the read_blocks
# disassembly: used-ring ptr at +592, idx at +600, last_used at +608,
# used_idx() arg at +624), plus per-thread backtraces/stack windows and the
# spin-site disassembly.
set pagination off
set confirm off
set remotetimeout 10
# architecture is auto-detected from the ELF below (set architecture
# Loongarch64 explicitly only if auto-detect fails)
file /input/kernel
target remote 127.0.0.1:1234
# Stop all vCPUs (QEMU gdbstub interrupt == monitor stop)
interrupt
echo \n===== INFO THREADS =====\n
info threads
echo \n===== PER-THREAD FULL REGISTERS =====\n
thread apply all info registers
echo \n===== PER-THREAD PC/RA/SP =====\n
thread apply all info registers pc ra sp
echo \n===== PER-THREAD BACKTRACE =====\n
thread apply all bt
echo \n===== PER-THREAD STACK WINDOW (256x64-bit from $sp) =====\n
thread apply all x/256gx $sp
echo \n===== EXT4_GLOBAL LOCK BYTE (spinners carry the lock addr in r9) =====\n
thread apply all x/bx $r9
echo \n===== VIRTIO QUEUE STRUCT (per-thread $s0, wide) =====\n
thread apply all x/96gx $s0
echo \n===== SPIN-SITE DISASSEMBLY (EXT4_GLOBAL readat lock) =====\n
x/16i 0x900000008009ec10
echo \n===== SPIN-SITE DISASSEMBLY (executor exit_code lock) =====\n
x/16i 0x90000000800319a0
echo \n===== DONE =====\n
quit
