# Makefile for cross-compiling guest_socket_test.c
#
# Usage on cslab (contest container):
#   make rv   → guest_socket_test_rv (RISC-V64 static)
#   make la   → guest_socket_test_la (LoongArch64 static)
#   make all  → both
#   make clean

CC_RV = riscv64-linux-gnu-gcc
CC_LA = loongarch64-linux-gnu-gcc  # or loongarch64-unknown-linux-gnu-gcc

CFLAGS = -static -O2 -Wall -Wextra -Werror -pedantic

.PHONY: all rv la clean

all: rv la

rv: guest_socket_test_rv

la: guest_socket_test_la

guest_socket_test_rv: guest_socket_test.c
	$(CC_RV) $(CFLAGS) -o $@ $<

guest_socket_test_la: guest_socket_test.c
	$(CC_LA) $(CFLAGS) -o $@ $<

clean:
	rm -f guest_socket_test_rv guest_socket_test_la

# To run inside QEMU guest (after copying the binary to the image):
#   ./guest_socket_test_rv   # or
#   ./guest_socket_test_la
#
# Expected: all 73 checks PASS, exit 0.
# Current kernel: multiple FAILs expected (see N1_SOCKET_CONTRACT.md).
