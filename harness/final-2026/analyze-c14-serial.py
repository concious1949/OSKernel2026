#!/usr/bin/env python3
"""C14 archive-corruption boundary analysis for a c11diag serial log.

Usage: analyze-c14-serial.py <serial.log>

Rebuilds the per-archive chain the C14 kernel emits (round-3 shape):

  [C11F] OPEN i=<inode> p=<path>            inode <-> path binding
  [C11F] RENAME old=<temp> new=<final>      temp -> final (same inode)
  [C11F] WRITE i= p=<pathhash> o= l= h=     FS-layer write (hash over bytes written)
  [C11F] READ  i= p=<pathhash> o= l= h=     FS-layer read
  [C11F] SHADOW-BOUND i= p= path=           shadow bound to the archive inode
  [C11F] SHADOW-OTHER-INODE i= p= #n        write on a 2nd inode (explicit report)
  [C11F] SHADOW-OVERFLOW o= l= cap= #n      shadow capacity exceeded (explicit report)
  [C11F] SHADOW-CHECK i= o= l= cmp= bad=    bytes compared against the shadow
  [C11F] SHADOW-MISMATCH i= o= l= exp= act= #n   first differing byte (kernel verdict)
  [C11F]  sw=<hex>  [C11F]  aw=<hex>        32-byte windows around the error
  [C14K] (write|pwrite|writev|read) p= fd= ph= o= l= pre= post=   syscall layer
  [C11A] exec p= a=1                        tagged rustc (crate-name core)

Attribution joins (offline, deterministic, never guessing):
  1. syscall write (pre-hash) vs FS write hash at the same
     (path_hash, offset, length) in TIME ORDER — the syscall record precedes
     the FS record.  pre != FS hash => usercopy/buffer-lifetime corruption
     between the syscall boundary and the FS boundary; pre != post => the
     user buffer changed between syscall entry and completion.  A record
     with >=2 candidates in time order is AMBIGUOUS (no verdict).
  2. FS write vs FS read on the shadow inode: the kernel compares
     byte-for-byte and prints SHADOW-MISMATCH; the analyzer independently
     verifies that every read range on the shadow inode is COVERED by the
     union of the written ranges (a ~43 KiB write read back in 4 KiB chunks
     is covered; the exact-range ring of round-1 could never meet it).
  3. FS read vs syscall read (post-usercopy hash) at the same
     (path_hash, offset, length) in time order — the FS record precedes the
     syscall record.  A hash disagreement is read-path usercopy corruption.

Round-3 recognizes Rust's `.temp-archive/` directory and reports
PROBE-BIND-MISS when an archive-candidate write exists without a shadow bind.
"""
import re
import sys
from collections import defaultdict
from dataclasses import dataclass, field
from typing import Optional

WR_RE = re.compile(r"\[C11F\] WRITE i=(\d+) p=([0-9a-f]+) o=(0x[0-9a-f]+) l=(\d+) h=([0-9a-f]+)")
RD_RE = re.compile(r"\[C11F\] READ i=(\d+) p=([0-9a-f]+) o=(0x[0-9a-f]+) l=(\d+) h=([0-9a-f]+)")
OP_RE = re.compile(r"\[C11F\] OPEN i=(\d+) p=(.+)")
RN_RE = re.compile(r"\[C11F\] RENAME old=(.+) new=(.+)")
SB_RE = re.compile(r"\[C11F\] SHADOW-BOUND i=(\d+) p=([0-9a-f]+) path=(.+)")
SO_RE = re.compile(r"\[C11F\] SHADOW-OTHER-INODE i=(\d+) p=([0-9a-f]+) #(\d+)")
OV_RE = re.compile(r"\[C11F\] SHADOW-OVERFLOW o=(0x[0-9a-f]+) l=(\d+) cap=(0x[0-9a-f]+) #(\d+)")
SC_RE = re.compile(r"\[C11F\] SHADOW-CHECK i=(\d+) o=(0x[0-9a-f]+) l=(\d+) cmp=(\d+) bad=(\d+)")
SM_RE = re.compile(r"\[C11F\] SHADOW-MISMATCH i=(\d+) o=(0x[0-9a-f]+) l=(\d+) exp=(0x[0-9a-f]+) act=(0x[0-9a-f]+) #(\d+)")
SW_RE = re.compile(r"\[C11F\]  sw=([0-9a-f]+)")
AW_RE = re.compile(r"\[C11F\]  aw=([0-9a-f]+)")
# [C14K] <kind> p=<pid> fd=<fd> ph=<hash> o=<off> l=<len> pre=<h> post=<h>
KIO_RE = re.compile(
    r"\[C14K\] (write|pwrite|writev|read) p=(\d+) fd=(\d+) ph=([0-9a-f]+) "
    r"o=(0x[0-9a-f]+) l=(\d+) pre=([0-9a-f]+) post=([0-9a-f]+)"
)
K_RE = re.compile(r"\[C11K\] (open|rename|trunc|fsync) p=(\d+) a=(0x[0-9a-f]+) b=(0x[0-9a-f]+) c=(0x[0-9a-f]+) h=([0-9a-f]+)")
A_EXEC_RE = re.compile(r"\[C11A\] exec p=(\d+) a=(0x[0-9a-f]+)")
S_RE = re.compile(r"\[C11S\] write p=(\d+) fd=(\d+) off=(0x[0-9a-f]+) count=(\d+) h=([0-9a-f]+) b=([0-9a-f]+)")
ST_RE = re.compile(r"st_name|string table|could not compile core|error:")


def off(s):
    return int(s, 16)


def archive_candidate_path(path):
    """Paths belonging to the libcore archive write/rename chain."""
    return "libcore" in path or ".temp-archive/" in path


@dataclass
class Log:
    lines: list = field(default_factory=list)
    opens: dict = field(default_factory=lambda: defaultdict(set))      # inode -> paths
    ph_to_path: dict = field(default_factory=lambda: defaultdict(set))  # pathhash -> paths
    renames: list = field(default_factory=list)                        # (ln, old, new)
    fwrites: list = field(default_factory=list)                        # (ln, inode, ph, o, l, h)
    freads: list = field(default_factory=list)                         # (ln, inode, ph, o, l, h)
    shadow_bound: Optional[tuple] = None                               # (ln, inode, ph, path)
    other_inode: list = field(default_factory=list)                    # (ln, inode, ph, n)
    overflow: list = field(default_factory=list)                       # (ln, o, l, cap, n)
    checks: list = field(default_factory=list)                         # (ln, inode, o, l, cmp, bad)
    mismatches: list = field(default_factory=list)                     # (ln, inode, o, l, exp, act, n)
    windows: dict = field(default_factory=dict)                        # mismatch ln -> (sw, aw)
    sys_io: list = field(default_factory=list)                         # (ln, kind, pid, fd, ph, o, l, pre, post)
    sys_other: list = field(default_factory=list)                      # (ln, kind, pid, a, b, c, h)
    exec_tags: dict = field(default_factory=dict)
    samples: list = field(default_factory=list)
    st_lines: list = field(default_factory=list)                       # (ln, text)


def parse_log(text):
    log = Log()
    log.lines = text.splitlines()
    last_mm = None  # the sw=/aw= window lines FOLLOW the mismatch line
    for ln, line in enumerate(log.lines, 1):
        m = SW_RE.search(line)
        if m:
            if last_mm is not None:
                log.windows.setdefault(last_mm, ["", ""])[0] = m.group(1)
            continue
        m = AW_RE.search(line)
        if m:
            if last_mm is not None:
                log.windows.setdefault(last_mm, ["", ""])[1] = m.group(1)
            continue
        m = OP_RE.search(line)
        if m:
            inode, path = int(m.group(1)), m.group(2)
            log.opens[inode].add(path)
            log.ph_to_path[fnv(path)].add(path)
            continue
        m = RN_RE.search(line)
        if m:
            log.renames.append((ln, m.group(1), m.group(2)))
            continue
        m = SB_RE.search(line)
        if m:
            log.shadow_bound = (ln, int(m.group(1)), m.group(2), m.group(3))
            continue
        m = SO_RE.search(line)
        if m:
            log.other_inode.append((ln, int(m.group(1)), m.group(2), int(m.group(3))))
            continue
        m = OV_RE.search(line)
        if m:
            log.overflow.append((ln, off(m.group(1)), int(m.group(2)), off(m.group(3)), int(m.group(4))))
            continue
        m = SC_RE.search(line)
        if m:
            log.checks.append((ln, int(m.group(1)), off(m.group(2)), int(m.group(3)),
                               int(m.group(4)), int(m.group(5))))
            continue
        m = SM_RE.search(line)
        if m:
            log.mismatches.append((ln, int(m.group(1)), off(m.group(2)), int(m.group(3)),
                                   int(m.group(4), 16), int(m.group(5), 16), int(m.group(6))))
            last_mm = ln
            continue
        m = WR_RE.search(line)
        if m:
            log.fwrites.append((ln, int(m.group(1)), m.group(2), off(m.group(3)),
                                int(m.group(4)), m.group(5)))
            continue
        m = RD_RE.search(line)
        if m:
            log.freads.append((ln, int(m.group(1)), m.group(2), off(m.group(3)),
                               int(m.group(4)), m.group(5)))
            continue
        m = KIO_RE.search(line)
        if m:
            log.sys_io.append((ln, m.group(1), int(m.group(2)), int(m.group(3)),
                               m.group(4), off(m.group(5)), int(m.group(6)),
                               m.group(7), m.group(8)))
            continue
        m = K_RE.search(line)
        if m:
            log.sys_other.append((ln, m.group(1), int(m.group(2)), m.group(3),
                                  m.group(4), m.group(5), m.group(6)))
            continue
        m = A_EXEC_RE.search(line)
        if m:
            log.exec_tags[int(m.group(1))] = m.group(2)
            continue
        m = S_RE.search(line)
        if m:
            log.samples.append((ln, int(m.group(1)), int(m.group(2)), off(m.group(3)),
                                int(m.group(4)), m.group(5), m.group(6)))
            continue
        if ST_RE.search(line):
            log.st_lines.append((ln, line.strip()))
    return log


def fnv(s):
    """fnv-1a 32 over UTF-8 bytes, mirroring devices::utils::fnv1a32."""
    h = 0x811C9DC5
    for b in s.encode("utf-8"):
        h = (h ^ b) * 0x01000193 & 0xFFFFFFFF
    return format(h, "08x")


def merge_ranges(ranges):
    """[(o, l)] -> merged disjoint [(start, end)] sorted by start."""
    spans = sorted((o, o + l) for o, l in ranges)
    out = []
    for s, e in spans:
        if out and s <= out[-1][1]:
            out[-1] = (out[-1][0], max(out[-1][1], e))
        else:
            out.append((s, e))
    return out


def uncovered(ranges, o, l):
    """Sub-ranges of [o, o+l) not covered by the merged write ranges."""
    gaps = []
    cur = o
    for s, e in ranges:
        if e <= cur:
            continue
        if s > cur:
            gaps.append((cur, min(s, o + l)))
        cur = max(cur, e)
        if cur >= o + l:
            break
    if cur < o + l:
        gaps.append((cur, o + l))
    return gaps


def join(log):
    """Deterministic attribution.  Returns a report dict; never guesses.

    Time-order direction: the FS layer prints its record DURING the
    operation (inside ext4fs readat/writeat), while the syscall-layer
    record prints after the syscall completes — so the FS record always
    precedes the syscall record for the same data.  Each syscall record
    is paired with the LATEST prior unconsumed FS record with the same
    (path_hash, offset, len); zero candidates => UNPAIRED, two or more
    candidates => AMBIGUOUS (no verdict, nothing consumed).
    """
    r = {
        "write_pairs": [],   # (fsln, fsinode, sln, kind, pid, fd, ph, o, l, pre, post, fsh, verdict)
        "read_pairs": [],    # (fsln, frh, sln, pid, fd, ph, o, l, post, verdict)
        "write_counts": defaultdict(int),
        "read_counts": defaultdict(int),
        "unpaired_fs": {"write": 0, "read": 0},
        "coverage": None,    # {inode, writes, reads, paths, results, bad_reads}
        "checks": {},        # {inode: (records, cmp_sum, bad_sum)}
        "archive_writes": [],
        "probe_bind_miss": False,
    }
    archive_paths = {
        path for paths in log.ph_to_path.values() for path in paths
        if archive_candidate_path(path)
    }
    r["archive_writes"] = [f for f in log.fwrites
                            if any(path in archive_paths
                                   for path in log.ph_to_path.get(f[2], ()))]
    r["probe_bind_miss"] = bool(r["archive_writes"] and log.shadow_bound is None)
    # --- 1. syscall write/pwrite/writev <-> FS write ---
    consumed = set()
    for (sln, kind, pid, fd, ph, o, l, pre, post) in sorted(log.sys_io, key=lambda x: x[0]):
        if kind == "read":
            continue
        cands = [f for f in log.fwrites
                 if f[2] == ph and f[3] == o and f[4] == l and f[0] < sln and f[0] not in consumed]
        cands.sort(key=lambda f: f[0])
        if len(cands) == 1:
            fln, inode, fph, fo, fl, fh = cands[0]
            consumed.add(fln)
            if pre != post:
                verdict = "MUTATION-SUSPECT"
            elif pre != fh:
                verdict = "USERICOPY-SUSPECT"
            else:
                verdict = "CLEAN"
            r["write_pairs"].append((fln, inode, sln, kind, pid, fd, ph, o, l, pre, post, fh, verdict))
            r["write_counts"][verdict] += 1
        elif len(cands) == 0:
            r["write_counts"]["UNPAIRED"] += 1
            r["write_pairs"].append((None, None, sln, kind, pid, fd, ph, o, l, pre, post, None, "UNPAIRED"))
        else:
            r["write_counts"]["AMBIGUOUS"] += 1
            r["write_pairs"].append((None, None, sln, kind, pid, fd, ph, o, l, pre, post, None, "AMBIGUOUS"))
    r["write_counts"]["paired"] = (
        r["write_counts"]["CLEAN"]
        + r["write_counts"]["USERICOPY-SUSPECT"]
        + r["write_counts"]["MUTATION-SUSPECT"]
    )
    r["unpaired_fs"]["write"] = sum(
        1 for f in log.fwrites if f[0] not in consumed
    )
    # --- 2. FS read <-> syscall read ---
    consumed_r = set()
    for (sln, kind, pid, fd, ph, o, l, pre, post) in sorted(log.sys_io, key=lambda x: x[0]):
        if kind != "read":
            continue
        cands = [f for f in log.freads
                 if f[2] == ph and f[3] == o and f[4] == l and f[0] < sln and f[0] not in consumed_r]
        cands.sort(key=lambda f: f[0])
        if len(cands) == 1:
            fln, inode, fph, fo, fl, fh = cands[0]
            consumed_r.add(fln)
            verdict = "READ-USERICOPY-SUSPECT" if fh != post else "CLEAN"
            r["read_pairs"].append((fln, fh, sln, pid, fd, ph, o, l, post, verdict))
            r["read_counts"][verdict] += 1
        elif len(cands) == 0:
            r["read_counts"]["UNPAIRED"] += 1
            r["read_pairs"].append((None, None, None, pid, fd, ph, o, l, post, "UNPAIRED"))
        else:
            r["read_counts"]["AMBIGUOUS"] += 1
            r["read_pairs"].append((None, None, None, pid, fd, ph, o, l, post, "AMBIGUOUS"))
    r["read_counts"]["paired"] = (
        r["read_counts"]["CLEAN"] + r["read_counts"]["READ-USERICOPY-SUSPECT"]
    )
    r["unpaired_fs"]["read"] = sum(
        1 for f in log.freads if f[0] not in consumed_r
    )
    # --- 3. shadow-inode read coverage ---
    if log.shadow_bound is not None:
        sinode = log.shadow_bound[1]
        wr = [f for f in log.fwrites if f[1] == sinode]
        spans = merge_ranges([(f[3], f[4]) for f in wr])
        results, bad = [], 0
        for (fln, inode, ph, o, l, h) in sorted(log.freads, key=lambda x: x[0]):
            if inode != sinode:
                continue
            gaps = uncovered(spans, o, l)
            if gaps:
                bad += 1
            results.append((fln, o, l, gaps))
        paths = sorted(log.opens.get(sinode, []))[:4]
        r["coverage"] = {
            "inode": sinode, "writes": len(wr), "reads": len(results),
            "paths": paths, "results": results, "bad_reads": bad,
        }
    # shadow-check accounting
    per_ino = defaultdict(lambda: [0, 0, 0])
    for (ln, inode, o, l, cmp_, bad) in log.checks:
        per_ino[inode][0] += 1
        per_ino[inode][1] += cmp_
        per_ino[inode][2] += bad
    r["checks"] = dict(per_ino)
    return r


def render(log, r):
    out = []
    a = out.append
    a("== C14 boundary summary ==")
    a(f"lines={len(log.lines)} exec_tags={log.exec_tags}")
    if log.shadow_bound is not None:
        _, inode, ph, path = log.shadow_bound
        a(f"SHADOW-BOUND: i={inode} p={ph} path={path}")
    else:
        a("SHADOW-BOUND: none — archive-write phase not reached (round-1 shape)")
    a(f"OPEN records={sum(len(v) for v in log.opens.values())} distinct inodes={len(log.opens)}")
    a(f"RENAME records={len(log.renames)}")
    a(f"FS WRITE records={len(log.fwrites)} FS READ records={len(log.freads)}")
    a(f"archive-candidate FS WRITE records={len(r['archive_writes'])}")
    if r["probe_bind_miss"]:
        a("PROBE-BIND-MISS: archive writes exist but SHADOW-BOUND is absent")
    a(f"SHADOW-OTHER-INODE records={len(log.other_inode)}  "
      f"SHADOW-OVERFLOW records={len(log.overflow)}")
    for (ln, o, l, cap, n) in log.overflow[:4]:
        a(f"  overflow L{ln} o={o:#x} l={l} cap={cap:#x} #={n}")
    check_total = sum(v[1] for v in r["checks"].values())
    check_bad = sum(v[2] for v in r["checks"].values())
    check_recs = sum(v[0] for v in r["checks"].values())
    a(f"SHADOW-CHECK records={check_recs} (compared bytes={check_total}, bad bytes={check_bad})")
    a(f"SHADOW-MISMATCH (kernel) records={len(log.mismatches)}")
    a(f"syscall C14K records: "
      + " ".join(f"{k}={sum(1 for s in log.sys_io if s[1] == k)}" for k in ("write", "pwrite", "writev", "read")))
    a(f"archive-failure candidate lines={len(log.st_lines)}")

    a("\n-- syscall write/pwrite/writev <-> FS write (path_hash+offset+len, time-ordered) --")
    wc = r["write_counts"]
    a(f"  paired={wc['paired']} clean={wc['CLEAN']} USERICOPY-SUSPECT={wc['USERICOPY-SUSPECT']} "
      f"MUTATION-SUSPECT={wc['MUTATION-SUSPECT']} AMBIGUOUS={wc['AMBIGUOUS']} UNPAIRED={wc['UNPAIRED']}")
    shown = 0
    for (fln, inode, sln, kind, pid, fd, ph, o, l, pre, post, fh, verdict) in r["write_pairs"]:
        if verdict == "CLEAN":
            continue
        shown += 1
        if shown > 20:
            break
        if verdict == "AMBIGUOUS":
            a(f"  L{sln} sys-{kind} p={pid} fd={fd} ph={ph} o={o:#x} l={l} pre={pre} post={post} "
              f"-> AMBIGUOUS (>=2 FS records in time order; no verdict)")
        elif fln is None:
            a(f"  L{sln} sys-{kind} p={pid} fd={fd} ph={ph} o={o:#x} l={l} pre={pre} post={post} "
              f"-> UNPAIRED (no FS record with same ph/off/len after it)")
        else:
            a(f"  L{fln} FS-write i={inode} ph={ph} o={o:#x} l={l} h={fh} "
              f"! L{sln} sys-{kind} p={pid} fd={fd} pre={pre} post={post} -> {verdict}")

    a("\n-- FS read <-> syscall read (path_hash+offset+len, time-ordered) --")
    rc = r["read_counts"]
    a(f"  paired={rc['paired']} clean={rc['CLEAN']} READ-USERICOPY-SUSPECT={rc['READ-USERICOPY-SUSPECT']} "
      f"AMBIGUOUS={rc['AMBIGUOUS']} UNPAIRED={rc['UNPAIRED']}")
    shown = 0
    for (fln, h, sln, pid, fd, ph, o, l, post, verdict) in r["read_pairs"]:
        if verdict == "CLEAN":
            continue
        shown += 1
        if shown > 20:
            break
        if verdict == "AMBIGUOUS":
            a(f"  L{fln} FS-read h={h} ph={ph} o={o:#x} l={l} -> AMBIGUOUS "
              f"(>=2 syscall reads in time order; no verdict)")
        elif sln is None:
            a(f"  L{fln} FS-read h={h} ph={ph} o={o:#x} l={l} -> UNPAIRED "
              f"(no syscall read with same ph/off/len after it)")
        else:
            a(f"  L{fln} FS-read h={h} ! L{sln} sys-read p={pid} fd={fd} post={post} -> {verdict}")
    a(f"  FS records with no syscall record (rate-limit/path divergence): "
      f"write={r['unpaired_fs']['write']} read={r['unpaired_fs']['read']}")

    a("\n-- shadow-inode read coverage --")
    if r["coverage"] is None:
        a("  (shadow never bound — no coverage check possible)")
    else:
        c = r["coverage"]
        a(f"  inode {c['inode']}: writes={c['writes']} reads={c['reads']} paths={c['paths']}")
        for (fln, o, l, gaps) in c["results"]:
            if gaps:
                g0, g1 = gaps[0]
                a(f"    L{fln} read o={o:#x} l={l} UNCOVERED bytes [{g0:#x}, {g1:#x})")
        a(f"  -> {c['bad_reads']}/{c['reads']} reads have uncovered bytes")

    if log.mismatches:
        a("\n-- first SHADOW-MISMATCH detail (kernel byte verdict) --")
        for (mln, inode, o, l, exp, act, n) in log.mismatches[:5]:
            a(f"  L{mln} i={inode} o={o:#x} l={l} exp={exp:#04x} act={act:#04x} #={n}")
            sw, aw = log.windows.get(mln, ("", ""))
            a(f"    sw={sw}")
            a(f"    aw={aw}")

    a("\n-- archive failure chain --")
    if not log.st_lines:
        a("  NO st_name/could-not-compile line in this window "
          "(TIME-RED or clean-window evidence)")
    else:
        for fln, line in log.st_lines:
            a(f"  L{fln} {line}")
        fln = log.st_lines[-1][0]
        lib_ren = [r for r in log.renames if "libcore" in r[2]]
        if lib_ren:
            rln, old, new = lib_ren[-1]
            a(f"  last libcore rename: L{rln} old={old} new={new}")
            inos = [i for i, ps in log.opens.items() if old in ps or new in ps]
            a(f"  inodes bound to that rename: {inos}")
            for inode in inos:
                ws = [f for f in log.fwrites if f[1] == inode]
                rs = [f for f in log.freads if f[1] == inode]
                a(f"  inode {inode}: writes={len(ws)} reads={len(rs)}")
                if ws:
                    a(f"    first write: L{ws[0][0]} o={ws[0][3]:#x} l={ws[0][4]} h={ws[0][5]}")
                    a(f"    last  write: L{ws[-1][0]} o={ws[-1][3]:#x} l={ws[-1][4]} h={ws[-1][5]}")
                if rs:
                    a(f"    first read:  L{rs[0][0]} o={rs[0][3]:#x} l={rs[0][4]} h={rs[0][5]}")
                    a(f"    last  read:  L{rs[-1][0]} o={rs[-1][3]:#x} l={rs[-1][4]} h={rs[-1][5]}")
        else:
            a("  no libcore rename before the failure (check OPEN/WRITE records)")
    a("\n-- last 3 archive-failure context lines --")
    if log.st_lines:
        fln = log.st_lines[-1][0]
        for ln in range(max(1, fln - 3), min(len(log.lines), fln + 2) + 1):
            a(f"  L{ln} {log.lines[ln-1].strip()}")
    return "\n".join(out) + "\n"


def main(path):
    log = parse_log(open(path, encoding="utf-8", errors="replace").read())
    report = join(log)
    sys.stdout.write(render(log, report))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("usage: analyze-c14-serial.py <serial.log>", file=sys.stderr)
        sys.exit(2)
    main(sys.argv[1])
