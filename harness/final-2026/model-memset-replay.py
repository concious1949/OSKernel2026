#!/usr/bin/env python3
"""Faithful Python model of the kernel's MemSet + mmap/mprotect VMA machinery.

Verbatim port of kernel/kernel/src/tasks/memset.rs and syscall/mm.rs logic:
  - chunks of fixed capacity (CHUNK_CAP), spine = last area of each chunk
  - push with C14 tail rule (append below tail sets unsorted)
  - sort_rebuild: per-chunk sort + k-way merge using swap_remove(0) + chunking
  - sub_area: entry sort_rebuild if unsorted; partition_point first; chunk
    walk breaking at first area with start >= end; MemArea::sub four-way split;
    extend(new_set) via push
  - sys_mmap: FIXED -> sub_area on overlap; non-fixed -> EINVAL on overlap
  - sys_mprotect: validate range covered, per-area protect_area_range split
  - fault lookup: partition_point + contains check, linear fallback

Usage: model-memset.py <serial.log> <watch_start_hex> <watch_end_hex>
Replays task=339 events in serial order and prints the state of the watch
window at each event touching it, plus the fault-lookup result at the storm.
"""
import re
import sys
from bisect import bisect_left

CHUNK_CAP = 4096  # 256 KiB / 64 B MemArea

REQ_RE = re.compile(
    r"\[mmap-request\] task=(\d+) requested=(0x[0-9a-f]+) selected=(0x[0-9a-f]+) "
    r"len=(0x[0-9a-f]+) prot=([A-Za-z0-9 |()]+?) mapping_flags=([A-Za-z0-9 |()]+?) "
    r"flags=([A-Za-z0-9 |()]+?) fd=(-?\d+) offset=(0x[0-9a-f]+)")
RES_RE = re.compile(
    r"\[mmap-result\] task=(\d+) addr=(0x[0-9a-f]+) len=(0x[0-9a-f]+) mapping_flags=([A-Za-z0-9 |()]+)")
MPR_RE = re.compile(
    r"\[mprotect-request\] task=(\d+) start=(0x[0-9a-f]+) len=(0x[0-9a-f]+) "
    r"prot=([A-Za-z0-9 |()]+?) mapping_flags=([A-Za-z0-9 |()]+)")
MPRES_RE = re.compile(
    r"\[mprotect-result\] task=(\d+) start=(0x[0-9a-f]+) end=(0x[0-9a-f]+) "
    r"mapping_flags=([A-Za-z0-9 |()]+?) resident_remaps=(\d+) result=([a-z]+)")
FF_RE = re.compile(r"\[first-fault\] reason=(\S+) task=(\d+).*badv=(0x[0-9a-f]+)")
SEG_RE = re.compile(r"\[SIGSEGV\] task=(\d+).*fault_addr=(0x[0-9a-f]+)")

def h(x): return int(x, 16)
def fmt(a): return f"0x{a:x}"

class Area:
    __slots__ = ("start", "len", "flags")
    def __init__(self, start, len_, flags):
        self.start, self.len, self.flags = start, len_, flags
    def end(self): return self.start + self.len
    def contains(self, a): return self.start <= a < self.end()
    def overlapping(self, s, e): return self.start < e and s < self.end()
    def __repr__(self):
        return f"[{fmt(self.start)},{fmt(self.end())}) {self.flags}"

class MemSet:
    def __init__(self):
        self.chunks = []
        self.unsorted = False

    def len(self):
        return sum(len(c) for c in self.chunks)

    def iter_(self):
        for c in self.chunks:
            yield from c

    def get(self, i):
        for c in self.chunks:
            if i < len(c):
                return c[i]
            i -= len(c)
        return None

    def push(self, area):
        tail_start = self.chunks[-1][-1].start if self.chunks and self.chunks[-1] else None
        unsorts = tail_start is not None and area.start < tail_start
        if not self.chunks or len(self.chunks[-1]) == CHUNK_CAP:
            self.chunks.append([])
        self.chunks[-1].append(area)
        if unsorts:
            self.unsorted = True

    def extend(self, areas):
        for a in areas:
            self.push(a)

    def sort_rebuild(self):
        if not self.chunks:
            self.unsorted = False
            return
        for c in self.chunks:
            c.sort(key=lambda a: a.start)
        k = len(self.chunks)
        total = self.len()
        out = []
        cur = []
        # CORRECTED: pick the chunk whose TAIL is the MAX start and pop() it
        # (O(1), order-preserving — no swap_remove scramble). Emitted order is
        # descending; reverse chunks + chunk order at the end for ascending.
        import os as _os
        correct = _os.environ.get("CORRECT_SORT", "1") == "1"
        for _ in range(total):
            best_ci = 0
            best_start = None
            for ci in range(k):
                if not self.chunks[ci]:
                    continue
                if correct:
                    # FIXED: max-start tail, pop() (order-preserving)
                    s = self.chunks[ci][-1].start
                    if best_start is None or s > best_start:
                        best_start = s
                        best_ci = ci
                else:
                    # BUGGY (C14 fix as committed): min-start head, swap_remove(0)
                    s = self.chunks[ci][0].start
                    if best_start is None or s < best_start:
                        best_start = s
                        best_ci = ci
            chunk = self.chunks[best_ci]
            if correct:
                area = chunk.pop()
            else:
                # emulate Vec::swap_remove(0): return head, replace with last, pop
                area = chunk[0]
                chunk[0] = chunk[-1]
                chunk.pop()
            cur.append(area)
            if len(cur) == CHUNK_CAP:
                out.append(cur)
                cur = []
        if cur:
            out.append(cur)
        if correct:
            for c in out:
                c.reverse()
            out.reverse()
        self.chunks = out
        self.unsorted = False

    def partition_point(self, pred):
        # spine binary search: last area of each chunk must be monotonic
        lo, hi = 0, len(self.chunks)
        while lo < hi:
            mid = (lo + hi) // 2
            if pred(self.chunks[mid][-1]):
                lo = mid + 1
            else:
                hi = mid
        if lo == len(self.chunks):
            return self.len()
        offset = sum(len(c) for c in self.chunks[:lo])
        c = self.chunks[lo]
        # slice partition_point within the boundary chunk
        p = bisect_left([a.start + a.len for a in c], 0)  # placeholder; replace below
        # simple linear partition within chunk (pred is monotonic in sorted lists)
        for i, a in enumerate(c):
            if not pred(a):
                return offset + i
        return offset + len(c)

    def sub_area(self, start, end):
        if self.unsorted:
            self.sort_rebuild()
        new_set = []
        # first overlapping area: partition_point + is_some_and overlap, else linear
        pp = self.partition_point(lambda a: a.start + a.len <= start)
        a0 = self.get(pp)
        if a0 is not None and a0.overlapping(start, end):
            first = pp
        else:
            first = self.len()
            for i, a in enumerate(self.iter_()):
                if a.overlapping(start, end):
                    first = i
                    break
        # locate chunk holding global index first
        remaining = first
        ci = 0
        while ci < len(self.chunks) and remaining >= len(self.chunks[ci]):
            remaining -= len(self.chunks[ci])
            ci += 1
        while ci < len(self.chunks):
            chunk = self.chunks[ci]
            i = remaining
            while i < len(chunk) and chunk[i].start < end:
                res = self._memarea_sub(chunk[i], start, end)
                if res is not None:
                    new_set.append(res)
                if chunk[i].len == 0:
                    chunk.pop(i)
                else:
                    i += 1
            empty = len(chunk) == 0
            stopped = i < len(chunk)
            if empty:
                self.chunks.pop(ci)
                remaining = 0
            elif stopped:
                break
            else:
                ci += 1
                remaining = 0
        self.extend(new_set)

    def _memarea_sub(self, area, start, end):
        """MemArea::sub verbatim (geometry only)."""
        if not area.overlapping(start, end):
            return None
        old_start = area.start
        rng = (area.start, area.end())
        jrng = (start, end)
        if rng[0] <= start < rng[1] and rng[0] <= end < rng[1]:
            area.len = start - area.start
            new_area_range = (end, rng[1])
            return Area(end, new_area_range[1] - end, area.flags)
        if jrng[0] <= area.start < jrng[1] and jrng[0] <= rng[1] <= jrng[1]:
            area.len = 0
            return None
        if rng[0] <= start < rng[1]:
            area.len = start - area.start
            return None
        if jrng[0] <= area.start < jrng[1]:
            area.len = area.start + area.len - end
            area.start = end
            return None
        return None

    def overlapping(self, s, e):
        return any(a.overlapping(s, e) for a in self.iter_())

    def fault_lookup(self, page):
        """user_cow_int's lookup: pp + contains check, else linear."""
        pp = self.partition_point(lambda a: a.start + a.len <= page)
        a = self.get(pp)
        if a is not None and a.contains(page):
            return a
        for a in self.iter_():
            if a.contains(page):
                return a
        return None

    def dump(self):
        for ci, c in enumerate(self.chunks):
            print(f"  chunk {ci} ({len(c)}): " + ", ".join(repr(a) for a in c[:8]) +
                  (" ..." if len(c) > 8 else ""))

def mprotect_on(memset, start, end, flags):
    """sys_mprotect: validate coverage (linear find), then per-area protect."""
    cursor = start
    while cursor < end:
        area = next((a for a in memset.iter_() if a.contains(cursor)), None)
        if area is None:
            return  # EFAULT/ENOMEM; no state change
        cursor = min(end, area.end())
    new_areas = []
    for area in list(memset.iter_()):
        ps = max(start, area.start)
        pe = min(end, area.end())
        if ps < pe:
            # protect_area_range: left stays in place, middle -> new area
            old_start = area.start
            old_end = area.end()
            if ps == old_start and pe == old_end:
                area.flags = flags
                continue
            if ps == old_start:
                area.start = pe
                area.len = old_end - pe
            elif pe == old_end:
                area.len = ps - old_start
            else:
                area.len = ps - old_start
            new_areas.append(Area(ps, pe - ps, flags))
    memset.extend(new_areas)

def main():
    path, wlo, whi = sys.argv[1], h(sys.argv[2]), h(sys.argv[3])
    ms = MemSet()
    events = []
    pending = []  # (line, kind, payload) recent for RES matching
    storms = []
    with open(path, newline="\n", errors="replace") as f:
        for ln, raw in enumerate(f, 1):
            s = raw.strip()
            m = REQ_RE.search(s)
            if m:
                tid = int(m.group(1))
                if tid != 339:
                    continue
                req, sel, ln_, prot, mfl, fl, fd, off = (h(m.group(2)), h(m.group(3)),
                    h(m.group(4)), m.group(5).strip(), m.group(6).strip(),
                    m.group(7).strip(), int(m.group(8)), h(m.group(9)))
                pending.append((ln, "REQ", (req, sel, ln_, prot, mfl, fl, fd, off)))
                if req == 0 and ms.overlapping(sel, sel + ln_):
                    # kernel EINVALs; no state change; mark
                    pass
                continue
            m = RES_RE.search(s)
            if m:
                tid = int(m.group(1))
                if tid != 339:
                    continue
                addr, ln_, mfl = h(m.group(2)), h(m.group(3)), m.group(4).strip()
                # match recent request at same addr (trace line may sit between)
                matched = None
                for i in range(len(pending) - 1, -1, -1):
                    ev = pending[i]
                    if ev[0] >= ln - 3 and ev[1] == "REQ" and ev[2][1] == addr:
                        matched = ev
                        del pending[i]
                        break
                if matched is None:
                    continue
                _, _, (req, sel, ln2, prot, mfl2, fl, fd, off) = matched
                if fl and "FIXED" in fl:
                    touched = [a for a in ms.iter_() if a.overlapping(addr, addr + ln_)]
                    ms.sub_area(addr, addr + ln_)
                    ms.push(Area(addr, ln_, mfl))
                    if addr < whi and wlo < addr + ln_:
                        events.append((ln, f"MAP_FIXED {mfl} [{fmt(addr)},{fmt(addr + ln_)})",
                                       [repr(a) for a in touched]))
                else:
                    if ms.overlapping(addr, addr + ln_):
                        continue  # EINVAL in kernel
                    ms.push(Area(addr, ln_, mfl))
                continue
            m = MPR_RE.search(s)
            if m:
                tid = int(m.group(1))
                if tid != 339:
                    continue
                start, ln_, prot, mfl = h(m.group(2)), h(m.group(3)), m.group(4).strip(), m.group(5).strip()
                pending.append((ln, "MPR", (start, ln_, prot, mfl)))
                continue
            m = MPRES_RE.search(s)
            if m:
                tid = int(m.group(1))
                if tid != 339:
                    continue
                start, end, mfl, remaps, res = h(m.group(2)), h(m.group(3)), m.group(4).strip(), int(m.group(5)), m.group(6)
                if res != "ok":
                    continue
                if start < whi and wlo < end:
                    events.append((ln, f"MPROTECT {mfl} [{fmt(start)},{fmt(end)})",
                                   [repr(a) for a in ms.iter_() if a.overlapping(start, end)]))
                mprotect_on(ms, start, end, mfl)
                continue
            m = FF_RE.search(s)
            if m:
                tid = int(m.group(2))
                if tid != 339:
                    continue
                va = h(m.group(3))
                look = ms.fault_lookup(va)
                storms.append((ln, "FIRST-FAULT", va, repr(look) if look else "NONE",
                               "unsorted" if ms.unsorted else "sorted"))
                continue
            m = SEG_RE.search(s)
            if m:
                tid = int(m.group(1))
                if tid != 339:
                    continue
                va = h(m.group(2))
                if not storms:
                    look = ms.fault_lookup(va)
                    storms.append((ln, "SEGV", va, repr(look) if look else "NONE",
                                   "unsorted" if ms.unsorted else "sorted"))
    print("== events touching the window ==")
    for ln, desc, touched in events:
        print(f"  L{ln:>6} {desc}")
        for t in touched:
            print(f"            replaced/overlapped: {t}")
    print("\n== fault-lookup results (first storm touch) ==")
    for ln, kind, va, look, order in storms[:4]:
        print(f"  L{ln} {kind} va={fmt(va)} -> lookup found: {look} [list {order}]")
    print("\n== state of the window at end of replay ==")
    for a in ms.iter_():
        if a.overlapping(wlo, whi):
            print(f"  {a}")
    print(f"\nchunks={len(ms.chunks)} areas={ms.len()} unsorted={ms.unsorted}")

if __name__ == "__main__":
    main()
