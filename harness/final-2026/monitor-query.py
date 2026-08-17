#!/usr/bin/env python3
# C15 deadlock/freeze capture: query the QEMU monitor over the unix socket.
# Run INSIDE the container (the socket is /tmp/mon.sock).  Prints the
# device-side virtio state (info virtio), per-cpu PCs (info cpus), and —
# when a CPU count argument is given — each CPU's full registers
# (`cpu N` + `info registers`), for the freeze-holder attribution.
import socket
import sys
import time

SOCK = "/tmp/mon.sock"
NCPU = int(sys.argv[1]) if len(sys.argv) > 1 else 0
out = sys.stdout


def query(s, cmd):
    s.sendall((cmd + "\n").encode())
    time.sleep(0.4)
    buf = b""
    try:
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            buf += chunk
            if b"(qemu) " in buf:
                break
    except socket.timeout:
        pass
    return buf.decode(errors="replace")


try:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(5)
    s.connect(SOCK)
except Exception as e:
    print("monitor connect failed: %r" % e)
    sys.exit(1)

for cmd in ["info cpus", "info virtio"]:
    print("===== %s =====" % cmd)
    print(query(s, cmd))
if NCPU:
    for i in range(NCPU):
        print("===== cpu %d: info registers =====" % i)
        # "cpu N" switches the monitor's current CPU for info registers.
        print(query(s, "cpu %d" % i))
        print(query(s, "info registers"))
s.close()
