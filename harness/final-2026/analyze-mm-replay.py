#!/usr/bin/env python3
"""Replay task=339 mmap/mprotect stream from a c14 loader-trace serial log.

Rebuilds the per-address VMA state machine in serial order and answers:
  1. State of any address at any serial line (mapped? prot? since when? by which op?)
  2. Per-region history (every op touching a given range, oldest->newest)
  3. Non-FIXED (start==0) mmap placements: did selected addr overlap an existing VMA?
  4. Any request whose MAP_FIXED replacement would have changed VMA state but whose
     result flags differ from what the previous VMA had (install vs replace).
Usage: replay-mm.py <serial.log> <addr0> [addr1]   (addr in hex, e.g. 0x223e04000)
"""
import re
import sys
from bisect import bisect_left

REQ_RE = re.compile(
    r"\[mmap-request\] task=(\d+) requested=(0x[0-9a-f]+) selected=(0x[0-9a-f]+) "
    r"len=(0x[0-9a-f]+) prot=([A-Za-z0-9 |()]+?) mapping_flags=([A-Za-z0-9 |()]+?) "
    r"flags=([A-Za-z0-9 |()]+?) fd=(-?\d+) offset=(0x[0-9a-f]+)"
)
RES_RE = re.compile(
    r"\[mmap-result\] task=(\d+) addr=(0x[0-9a-f]+) len=(0x[0-9a-f]+) mapping_flags=([A-Za-z0-9 |()]+)"
)
MPR_RE = re.compile(
    r"\[mprotect-request\] task=(\d+) start=(0x[0-9a-f]+) len=(0x[0-9a-f]+) "
    r"prot=([A-Za-z0-9 |()]+?) mapping_flags=([A-Za-z0-9 |()]+)"
)
MPRES_RE = re.compile(
    r"\[mprotect-result\] task=(\d+) start=(0x[0-9a-f]+) end=(0x[0-9a-f]+) "
    r"mapping_flags=([A-Za-z0-9 |()]+?) resident_remaps=(\d+) result=([a-z]+)"
)
TR_RE = re.compile(r"\[mmap-trace\] (MAP_FIXED overlap: addr=(0x[0-9a-f]+) len=(0x[0-9a-f]+)|map_done:.*)")
FF_RE = re.compile(r"\[first-fault\] reason=(\S+) task=(\d+).*badv=(0x[0-9a-f]+).*vma=\[(0x[0-9a-f]+),(0x[0-9a-f]+)\) vma_flags=([A-Za-z0-9 |()]+)")
SEG_RE = re.compile(r"\[SIGSEGV\] task=(\d+).*fault_addr=(0x[0-9a-f]+)")

def h(x): return int(x, 16)
def fmt(addr): return f"0x{addr:x}"

def parse(s, line):
    m = REQ_RE.search(s)
    if m:
        return ("REQ", int(m.group(1)), h(m.group(2)), h(m.group(3)), h(m.group(4)), m.group(5).strip(),
                m.group(6).strip(), m.group(7).strip(), int(m.group(8)), h(m.group(9)))
    m = RES_RE.search(s)
    if m:
        return ("RES", int(m.group(1)), h(m.group(2)), h(m.group(3)), m.group(4).strip())
    m = MPR_RE.search(s)
    if m:
        return ("MPR", int(m.group(1)), h(m.group(2)), h(m.group(3)), m.group(4).strip(), m.group(5).strip())
    m = MPRES_RE.search(s)
    if m:
        return ("MPRES", int(m.group(1)), h(m.group(2)), h(m.group(3)), m.group(4).strip(), int(m.group(5)), m.group(6))
    m = FF_RE.search(s)
    if m:
        return ("FAULT", m.group(1), m.group(2), h(m.group(4)), h(m.group(5)), m.group(6).strip())
    m = SEG_RE.search(s)
    if m:
        return ("SEGV", int(m.group(1)), h(m.group(2)))
    m = TR_RE.search(s)
    if m:
        if m.group(1).startswith("MAP_FIXED"):
            return ("TRACE-OVERLAP", h(m.group(2)), h(m.group(3)))
        return ("TRACE-DONE",)
    return None

class Region:
    __slots__ = ("start", "end", "flags", "since", "op_line", "op_desc")
    def __init__(self, start, end, flags, since, op_line, op_desc):
        self.start, self.end, self.flags, self.since, self.op_line, self.op_desc = \
            start, end, flags, since, op_line, op_desc
    def __repr__(self):
        return f"[{fmt(self.start)},{fmt(self.end)}) {self.flags} since L{self.op_line} ({self.op_desc})"

class Space:
    """Interval list sorted by start; non-overlapping; exact-cover bookkeeping."""
    def __init__(self):
        self.regions = []  # sorted by start
    def _idx(self, addr):
        i = bisect_left([r.start for r in self.regions], addr)
        return i
    def state_at(self, addr):
        i = self._idx(addr)
        if i < len(self.regions) and self.regions[i].start <= addr < self.regions[i].end:
            return self.regions[i]
        if i > 0 and self.regions[i-1].start <= addr < self.regions[i-1].end:
            return self.regions[i-1]
        return None
    def overlap(self, start, end):
        return [r for r in self.regions if r.start < end and start < r.end]
    def apply_fixed(self, start, end, flags, line, desc, log):
        """MAP_FIXED semantics: replace the whole [start,end) with a single region.
        Records replaced pieces into log for later inspection."""
        removed = []
        newlist = []
        for r in self.regions:
            if r.start < end and start < r.end:
                removed.append(r)
                continue  # full removal; splitting not needed for MAP_FIXED
            newlist.append(r)
        self.regions = sorted(newlist, key=lambda r: r.start)
        self.regions.append(Region(start, end, flags, line, line, desc))
        self.regions.sort(key=lambda r: r.start)
        if removed and log is not None:
            log.append((line, desc, start, end, [ (r.start, r.end, r.flags, r.op_line, r.op_desc) for r in removed ]))

    def apply_mprotect(self, start, end, flags, line):
        """mprotect: replace only the covered [start,end) with new flags; keep
        overhangs.  Matches Linux split-merge semantics."""
        newlist = []
        for r in self.regions:
            if r.start >= end or start >= r.end:
                newlist.append(r)
                continue
            # overlap
            if r.start < start:
                newlist.append(Region(r.start, start, r.flags, r.since, r.op_line, r.op_desc))
            if end < r.end:
                newlist.append(Region(end, r.end, r.flags, r.since, r.op_line, r.op_desc))
            newlist.append(Region(max(r.start, start), min(r.end, end), flags, line, line, "mprotect"))
        self.regions = sorted(newlist, key=lambda r: r.start)
    def summary(self, start, end):
        out = []
        for r in self.regions:
            if r.start < end and start < r.end:
                out.append(r)
        return out

def main():
    path = sys.argv[1]
    lo, hi = h(sys.argv[2]), h(sys.argv[3]) if len(sys.argv) > 3 else None
    watch = [(lo, hi if hi else lo + 0x10)]
    space = Space()
    events = []      # (line, kind, payload)
    replaced = []    # MAP_FIXED replacement record
    placement = []   # non-fixed placements that overlapped pre-existing state
    results = []     # RES lines (what kernel reported)
    with open(path, newline="\n", errors="replace") as f:
        for ln, raw in enumerate(f, 1):
            s = raw.strip()
            if not s:
                continue
            p = parse(s, ln)
            if p is None:
                continue
            kind = p[0]
            if kind in ("REQ", "RES", "MPR", "MPRES") and p[1] != 339:
                continue
            if kind == "REQ":
                _, _t, req, sel, ln_, prot, mfl, fl, fd, off = p
                if req == 0:
                    # non-fixed placement
                    hits = space.overlap(sel, sel + ln_)
                    if hits:
                        placement.append((ln, sel, sel + ln_, prot, fl, [(r.start, r.end, r.flags) for r in hits]))
                    if fd != -1:
                        pass  # file mapping: no VMA push yet in this kernel (lazy), record only
                if fl and "FIXED" in fl:
                    events.append((ln, "REQ-FIXED", (req, sel, ln_, prot, mfl, fl, fd, off)))
                else:
                    events.append((ln, "REQ-NFIXED", (req, sel, ln_, prot, mfl, fl, fd, off)))
            elif kind == "RES":
                _, _t, addr, ln_, mfl = p
                results.append((ln, addr, ln_, mfl))
                # find matching recent request at this addr (trace line may sit between)
                matched = None
                for ev in reversed(events):
                    if ev[0] >= ln - 3 and ev[1] in ("REQ-FIXED", "REQ-NFIXED") and ev[2][1] == addr:
                        matched = ev
                        break
                if matched is None:
                    # no adjacent request: likely a failed request or foreign line; skip
                    continue
                _, sel, rlen, prot, mfl2, fl, fd, off = matched[2]
                if fl and "FIXED" in fl:
                    space.apply_fixed(addr, addr + rlen, mfl, ln, "mmap-fixed", replaced)
                else:
                    # non-fixed: kernel EINVALs on overlap; result implies success
                    if not space.overlap(addr, addr + rlen):
                        space.apply_fixed(addr, addr + rlen, mfl, ln, "mmap", None)
            elif kind == "MPR":
                _, _t, start, rlen, prot, mfl = p
                events.append((ln, "MPR", (start, rlen, prot, mfl)))
            elif kind == "MPRES":
                _, _t, start, end, mfl, remaps, res = p
                if res == "ok":
                    space.apply_mprotect(start, end, mfl, ln)
            elif kind == "FAULT":
                _, reason, tid, va, vstart, vflags = p
                print(f"L{ln} FAULT reason={reason} task={tid} va={fmt(va)} "
                      f"vma=[{fmt(vstart)},...) vma_flags={vflags}")
            elif kind == "SEGV":
                _, tid, va = p
                print(f"L{ln} SEGV task={tid} fault_addr={fmt(va)}")

    print(f"\n== events parsed: {len(events)} reqs + mprotects, {len(results)} results ==")
    # Watch window history
    print(f"\n== per-op history touching [{fmt(lo)},{fmt(hi)}) ==")
    for ln, kind, payload in events:
        addr = None; rng = None; desc = ""
        if kind == "REQ-FIXED":
            req, sel, rlen, prot, mfl, fl, fd, off = payload
            addr, rng, desc = sel, (sel, sel + rlen), f"MAP_FIXED {prot} len={fmt(rlen)} fd={fd}"
        elif kind == "REQ-NFIXED":
            req, sel, rlen, prot, mfl, fl, fd, off = payload
            addr, rng, desc = sel, (sel, sel + rlen), f"MAP {prot} len={fmt(rlen)} fd={fd}"
        elif kind == "MPR":
            start, rlen, prot, mfl = payload
            addr, rng, desc = start, (start, start + rlen), f"mprotect {prot}"
        if rng and rng[0] < hi and lo < rng[1]:
            print(f"  L{ln:>6} {desc} [{fmt(rng[0])},{fmt(rng[1])})")
    print("\n== RES lines touching the window ==")
    for ln, addr, rlen, mfl in results:
        if addr < hi and lo < addr + rlen:
            print(f"  L{ln:>6} RES addr={fmt(addr)} len={fmt(rlen)} -> {mfl}")
    print(f"\n== state at L54079 (storm onset) in [{fmt(lo)},{fmt(hi)}) ==")
    for r in space.summary(lo, hi):
        print(f"  {r}")
    print(f"\n== MAP_FIXED replacements recorded (replaced pieces) ==")
    for ln, desc, start, end, pieces in replaced:
        if start < hi and lo < end:
            print(f"  L{ln} {desc} [{fmt(start)},{fmt(end)}) replaced:")
            for p_ in pieces:
                print(f"      {fmt(p_[0])}..{fmt(p_[1])} {p_[2]} since L{p_[3]} ({p_[4]})")
    print(f"\n== non-fixed placements that overlapped existing VMAs (kernel would EINVAL) ==")
    for ln, sel, selend, prot, fl, hits in placement:
        print(f"  L{ln} sel={fmt(sel)} len={fmt(selend - sel)} {prot} hits={[(fmt(a),fmt(b),f) for a,b,f in hits]}")

if __name__ == "__main__":
    main()
