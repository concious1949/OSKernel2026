#!/usr/bin/env python3
"""Post-process a C8 probe serial log: extract the [c8] trace, [first-fault]
block, SIGSEGV markers, and build outcome lines."""
import re
import sys

path = sys.argv[1]
lines = open(path, errors="replace").read().splitlines()

c8 = []
first_fault = []
segv = []
misc = []
for ln in lines:
    if "[c8]" in ln:
        c8.append(ln)
    if "[first-fault]" in ln or "[SIGSEGV]" in ln or "[SIGILL]" in ln:
        first_fault.append(ln)
    if "BUILDSTORM" in ln or "xtask rc=" in ln or "prebuild exit=" in ln or "pb1 exit=" in ln or "pb2 exit=" in ln:
        misc.append(ln)
    if "GROUP START" in ln or "GROUP END" in ln or "panic" in ln:
        misc.append(ln)

print("=== SIGSEGV / first-fault ===")
for ln in first_fault:
    print(ln)
print("=== build outcome ===")
for ln in misc:
    print(ln)
print("=== [c8] probe lines ===")
for ln in c8:
    print(ln)
