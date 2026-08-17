#!/usr/bin/env python3
# C15 deadlock-capture analyzer: scans a gdb-capture-a.txt for per-thread
# registers, stack code-words (256-word windows), the EXT4_GLOBAL lock
# byte, and the virtio queue struct — looking for the reentrant
# writeat->user_cow_int->readat chain and the lock-holder identity.
#
# Usage: analyze-deadlock-capture.py CAPTURE_DIR KERNEL_ELF_NM_DUMP
import re
import sys

capture_dir = sys.argv[1]
nm_file = sys.argv[2]

syms = []
for line in open(nm_file):
    p = line.split()
    if len(p) >= 3 and p[0].startswith('9000000080'):
        try:
            addr = int(p[0], 16)
        except ValueError:
            continue
        syms.append((addr, p[1], ' '.join(p[2:])))
syms.sort()


def encl(a):
    best = None
    for addr, typ, name in syms:
        if addr <= a and typ in ('t', 'T'):
            best = (addr, name)
    return best


TEXT_LO, TEXT_HI = 0x9000000080000000, 0x90000000800de000
KEY = ['writeat', 'readat', 'user_cow', 'lwext4', 'file_write', 'file_read',
       'fwrite', 'async', 'sys_write', 'sys_pwrite', 'sys_writev', 'open',
       'frame_alloc', 'read_blocks', 'Ext4', 'futex', 'Futex', 'Wait',
       'read_user', 'copy_from', 'resolve', 'memcpy', 'rename', 'stat']

capture = open(capture_dir + '/gdb-capture-a.txt').read()

# ---- registers ----
print("===== PER-THREAD REGISTERS =====")
regs = {}
for m in re.finditer(
        r'Thread (\d) \(Thread 1\.\d \(CPU#(\d)[^)]*\)\):\n(.*?)(?=\nThread \d|=====|$)', capture, re.S):
    tid, cpu, body = m.group(1), m.group(2), m.group(3)
    g = {}
    for rm in re.finditer(r'(r\d+|pc|badv)\s+0x([0-9a-f]+)', body):
        g[rm.group(1)] = int(rm.group(2), 16)
    regs[cpu] = g
    pc = g.get('pc')
    pc_sym = encl(pc) if pc else None
    pc_s = f"{pc:#x}" if pc else "?"
    pc_n = pc_sym[1] if pc_sym else "?"
    print(f"CPU#{cpu}: pc={pc_s} ({pc_n}) "
          f"ra={g.get('r1', 0):#x} sp={g.get('r3', 0):#x} r9={g.get('r9', 0):#x} "
          f"badv={g.get('badv', 0):#x}")

# ---- lock byte ----
print("\n===== EXT4_GLOBAL LOCK BYTE (x/bx $r9 per thread) =====")
for line in capture.splitlines():
    if re.match(r'0x[0-9a-f]+:\t0x[0-9a-f]+', line):
        m = re.match(r'0x([0-9a-f]+):\t0x([0-9a-f]+)', line)
        if m:
            print(f"  [{int(m.group(1),16):#x}] = {int(m.group(2),16)}")

# ---- stack windows ----
print("\n===== PER-THREAD STACK CODE-WORDS (deep) =====")
threads = {}
cur = None
for line in capture.splitlines():
    m = re.match(r'Thread (\d) \(Thread 1\.\d \(CPU#(\d)', line)
    if m:
        cur = 'CPU#' + m.group(2)
        threads[cur] = []
        continue
    m2 = re.match(r'0x([0-9a-f]+):\t(0x[0-9a-f]+)\t(0x[0-9a-f]+)', line)
    if m2 and cur:
        threads[cur].append((int(m2.group(1), 16), int(m2.group(2), 16), int(m2.group(3), 16)))

for tname, rows in threads.items():
    hits = []
    for base, v1, v2 in rows:
        for off, v in ((0, v1), (8, v2)):
            if TEXT_LO <= v < TEXT_HI:
                e = encl(v)
                if e:
                    hits.append((base + off, v, e[1]))
    interesting = [h for h in hits if any(k in h[2] for k in KEY)]
    print(f"===== {tname}: {len(hits)} code words, {len(interesting)} interesting =====")
    for addr, v, name in interesting:
        print(f"  [{addr:#x}] {v:#x} -> {name}")
    if len(interesting) > 12:
        print(f"  ... (+{len(interesting)-12} more)")
