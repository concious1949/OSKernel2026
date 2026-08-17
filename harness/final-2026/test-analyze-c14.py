#!/usr/bin/env python3
"""Synthetic-log unit tests for analyze-c14-serial.py (C14 round-3).

Six plan-mandated scenarios:
  1. Different files with the same (offset, length) must NOT correlate.
  2. A 43 KiB write compared correctly against multiple 4 KiB reads.
  3. A pre-rename write and a post-rename same-inode read correlate.
  4. A single-byte error yields the precise first_bad (kernel shadow
     verdict parsed and reported with its 32-byte windows).
  5. writev records use the REAL per-iovec file offsets.
  6. Ambiguous records return AMBIGUOUS, never a false mismatch.
  7. Rust `.temp-archive/` writes without a bind return PROBE-BIND-MISS.

Usage: python3 test-analyze-c14.py   (exit 0 = all pass)
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location(
    "analyze_c14_serial", os.path.join(HERE, "analyze-c14-serial.py")
)
ana = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ana)

P_A = "/work/tgoskits/target/riscv64gc-unknown-linux-musl/release/deps/libcore-aaa.rlib"
P_B = "/work/tgoskits/target/riscv64gc-unknown-linux-musl/release/deps/libcore-bbb.rlib"
P_TMP = "/work/tgoskits/target/riscv64gc-unknown-linux-musl/release/deps/libcore-ccc.rlib.tmpXXXX"
P_FIN = "/work/tgoskits/target/riscv64gc-unknown-linux-musl/release/deps/libcore-ccc.rlib"

FAILURES = []


def check(name, cond, detail=""):
    if cond:
        print(f"PASS {name}")
    else:
        print(f"FAIL {name} {detail}")
        FAILURES.append(name)


def run(log_text):
    log = ana.parse_log(log_text)
    return log, ana.join(log)


# --- 1. different files, same (offset, length): no correlation ---------------
def test_cross_file():
    ph_a, ph_b = ana.fnv(P_A), ana.fnv(P_B)
    text = "\n".join([
        f"[C11F] OPEN i=100 p={P_A}",
        f"[C11F] OPEN i=200 p={P_B}",
        f"[C11F] WRITE i=100 p={ph_a} o=0x0 l=100 h=11111111",
        f"[C11F] WRITE i=200 p={ph_b} o=0x0 l=100 h=22222222",
        f"[C14K] write p=258 fd=3 ph={ph_a} o=0x0 l=100 pre=11111111 post=11111111",
    ])
    log, rep = run(text)
    c = rep["write_counts"]
    check("1a pair only within same path_hash",
          c["paired"] == 1 and c["CLEAN"] == 1,
          f"counts={dict(c)}")
    check("1b no cross-file pairing, no false suspect",
          c["USERICOPY-SUSPECT"] == 0 and c["AMBIGUOUS"] == 0,
          f"counts={dict(c)}")
    check("1c other file's FS record left unpaired, not consumed",
          rep["unpaired_fs"]["write"] == 1,
          f"unpaired_fs={rep['unpaired_fs']}")


# --- 2. 43 KiB write vs multiple 4 KiB reads: coverage, no false verdict ----
def test_big_write_small_reads():
    ph = ana.fnv(P_TMP)
    lines = [
        f"[C11F] OPEN i=7 p={P_TMP}",
        f"[C11F] SHADOW-BOUND i=7 p={ph} path={P_TMP}",
        f"[C11F] WRITE i=7 p={ph} o=0x0 l=43008 h=33333333",
    ]
    for o in (0x0, 0x1000, 0x2000, 0x3000):
        lines.append(f"[C11F] READ i=7 p={ph} o={o:#x} l=4096 h=44444444")
        lines.append(f"[C11F] SHADOW-CHECK i=7 o={o:#x} l=4096 cmp=4096 bad=0")
    text = "\n".join(lines)
    log, rep = run(text)
    cov = rep["coverage"]
    check("2a shadow bound to the archive inode", cov is not None and cov["inode"] == 7)
    check("2b every 4 KiB read covered by the 43 KiB write",
          cov is not None and cov["reads"] == 4 and cov["bad_reads"] == 0,
          f"coverage={cov}")
    check("2c no kernel mismatch, no false analyzer verdict",
          len(log.mismatches) == 0
          and rep["write_counts"]["USERICOPY-SUSPECT"] == 0
          and rep["read_counts"]["READ-USERICOPY-SUSPECT"] == 0)


# --- 3. rename crossing: temp write meets final-name read via inode ---------
def test_rename_cross():
    ph_t, ph_f = ana.fnv(P_TMP), ana.fnv(P_FIN)
    text = "\n".join([
        f"[C11F] OPEN i=9 p={P_TMP}",
        f"[C11F] OPEN i=9 p={P_FIN}",
        f"[C11F] RENAME old={P_TMP} new={P_FIN}",
        f"[C11F] SHADOW-BOUND i=9 p={ph_t} path={P_TMP}",
        f"[C11F] WRITE i=9 p={ph_t} o=0x0 l=100 h=55555555",
        f"[C11F] READ i=9 p={ph_f} o=0x0 l=100 h=55555555",
        f"[C11F] SHADOW-CHECK i=9 o=0x0 l=100 cmp=100 bad=0",
    ])
    log, rep = run(text)
    cov = rep["coverage"]
    check("3a same-inode read pairs across the rename (covered)",
          cov is not None and cov["reads"] == 1 and cov["bad_reads"] == 0,
          f"coverage={cov}")
    check("3b no mismatch across the rename", len(log.mismatches) == 0)
    check("3c rename recorded", len(log.renames) == 1 and "libcore" in log.renames[0][2])


# --- 4. single-byte error: precise first_bad from the kernel shadow ---------
def test_first_bad():
    ph = ana.fnv(P_FIN)
    sw = "41" * 32
    aw = "41" * 21 + "00" + "41" * 10
    text = "\n".join([
        f"[C11F] OPEN i=11 p={P_FIN}",
        f"[C11F] SHADOW-BOUND i=11 p={ph} path={P_FIN}",
        f"[C11F] WRITE i=11 p={ph} o=0x0 l=100 h=66666666",
        f"[C14K] write p=258 fd=3 ph={ph} o=0x0 l=100 pre=66666666 post=66666666",
        f"[C11F] READ i=11 p={ph} o=0x0 l=100 h=77777777",
        f"[C11F] SHADOW-CHECK i=11 o=0x0 l=100 cmp=100 bad=1",
        f"[C11F] SHADOW-MISMATCH i=11 o=0x2a l=100 exp=0x41 act=0x00 #0",
        f"[C11F]  sw={sw}",
        f"[C11F]  aw={aw}",
    ])
    log, rep = run(text)
    check("4a kernel mismatch parsed with exact first_bad/bytes",
          len(log.mismatches) == 1
          and log.mismatches[0][2] == 0x2a
          and log.mismatches[0][4] == 0x41
          and log.mismatches[0][5] == 0x00,
          f"mismatches={log.mismatches}")
    check("4b 32-byte windows attached",
          log.windows.get(log.mismatches[0][0]) == [sw, aw],
          f"windows={log.windows}")
    out = ana.render(log, rep)
    check("4c render shows offset, expected/actual, windows",
          "o=0x2a" in out and "exp=0x41 act=0x00" in out
          and f"sw={sw}" in out and f"aw={aw}" in out)
    c = rep["write_counts"]
    check("4d syscall<->FS boundary still CLEAN (layered attribution)",
          c["paired"] == 1 and c["CLEAN"] == 1,
          f"counts={dict(c)}")


# --- 5. writev uses REAL per-iovec file offsets ------------------------------
def test_writev_real_offsets():
    ph = ana.fnv(P_FIN)
    text = "\n".join([
        f"[C11F] OPEN i=13 p={P_FIN}",
        f"[C11F] WRITE i=13 p={ph} o=0x0 l=100 h=88888888",
        f"[C14K] writev p=258 fd=3 ph={ph} o=0x0 l=100 pre=88888888 post=88888888",
        f"[C11F] WRITE i=13 p={ph} o=0x64 l=200 h=99999999",
        f"[C14K] writev p=258 fd=3 ph={ph} o=0x64 l=200 pre=99999999 post=99999999",
    ])
    log, rep = run(text)
    c = rep["write_counts"]
    check("5a both iovecs pair on their real offsets",
          c["paired"] == 2 and c["CLEAN"] == 2,
          f"counts={dict(c)}")
    check("5b no ambiguity/unpaired",
          c["AMBIGUOUS"] == 0 and c["UNPAIRED"] == 0
          and rep["unpaired_fs"]["write"] == 0)


# --- 6. ambiguous records: AMBIGUOUS, never a false mismatch -----------------
def test_ambiguous():
    ph = ana.fnv(P_FIN)
    text = "\n".join([
        f"[C11F] OPEN i=15 p={P_FIN}",
        f"[C11F] WRITE i=15 p={ph} o=0x0 l=100 h=aaaaaaaa",
        f"[C11F] WRITE i=15 p={ph} o=0x0 l=100 h=bbbbbbbb",
        f"[C14K] write p=258 fd=3 ph={ph} o=0x0 l=100 pre=aaaaaaaa post=aaaaaaaa",
        f"[C11F] READ i=15 p={ph} o=0x200 l=64 h=cccccccc",
        f"[C11F] READ i=15 p={ph} o=0x200 l=64 h=dddddddd",
        f"[C14K] read p=258 fd=3 ph={ph} o=0x200 l=64 pre=00000000 post=cccccccc",
    ])
    log, rep = run(text)
    wc, rc = rep["write_counts"], rep["read_counts"]
    check("6a two FS candidates -> AMBIGUOUS (write side), no verdict",
          wc["AMBIGUOUS"] == 1 and wc["paired"] == 0
          and wc["USERICOPY-SUSPECT"] == 0,
          f"counts={dict(wc)}")
    check("6b two FS candidates -> AMBIGUOUS (read side), no verdict",
          rc["AMBIGUOUS"] == 1 and rc["paired"] == 0
          and rc["READ-USERICOPY-SUSPECT"] == 0,
          f"counts={dict(rc)}")
    check("6c nothing consumed by an AMBIGUOUS record",
          rep["unpaired_fs"] == {"write": 2, "read": 2},
          f"unpaired_fs={rep['unpaired_fs']}")


# --- 7. archive temp directory is recognized even without "libcore" --------
def test_archive_bind_miss():
    p = "/work/tgoskits/target/riscv64gc-unknown-linux-musl/release/deps/.tmpQagH6Q.temp-archive/tmp.a"
    ph = ana.fnv(p)
    text = "\n".join([
        f"[C11F] OPEN i=21 p={p}",
        f"[C11F] WRITE i=21 p={ph} o=0x0 l=4096 h=abababab",
    ])
    log, rep = run(text)
    check("7a temp archive write is recognized", len(rep["archive_writes"]) == 1)
    check("7b missing bind is explicit", rep["probe_bind_miss"] is True)


def main():
    for t in (test_cross_file, test_big_write_small_reads, test_rename_cross,
              test_first_bad, test_writev_real_offsets, test_ambiguous,
              test_archive_bind_miss):
        t()
    if FAILURES:
        print(f"\n{len(FAILURES)} FAILURE(S): {FAILURES}")
        sys.exit(1)
    print("\nall analyzer synthetic tests passed")


if __name__ == "__main__":
    main()
