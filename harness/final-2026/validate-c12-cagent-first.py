#!/usr/bin/env python3
"""C12 CAgent-first OJ-shape diagnostic validator (DIAGNOSTIC, never official).

Verifies that a C12 run proves:
  - CAgent runs serially BEFORE BuildStorm (START order, END, code 0)
  - the ten official CAgent testcase names appear exactly once each, all pass
  - the official reference judge scores 10/10
  - BuildStorm toolchain + minibuild still pass afterwards
  - the QEMU command matches the OJ shape (RV -m 16G -smp 8, LA -m 36G
    -smp 12, no -snapshot) per the recorded metadata
  - zero kernel panics / EXEC-SLOT markers in the serial log
  - termination is a clean shutdown (0) or a recorded host stop (143)

Usage:
  validate-c12-cagent-first.py --serial <serial.log> --metadata <run-metadata.txt>
      --arch rv|la --qemu-status <qemu-status.txt> [--judge <judge_cagent-glibc.py>]
      [--termination-reason <termination-reason.txt>]

Exit: 0 = GREEN, 1 = RED, 2 = usage/IO error.
"""

import argparse
import json
import re
import subprocess
import sys

TESTS = [
    "factorial",
    "date",
    "network",
    "cpu",
    "kernel",
    "fs-create",
    "fs-readwrite",
    "fs-directory",
    "fs-search",
    "fs-usage",
]

DEFAULT_JUDGE = (
    "/data/users/yxzhang/projects/oskernel-final-2026/"
    "2026OSImage-Pub/.local/official-assets/b5ec6ef8/source/judge/judge_cagent-glibc.py"
)

CHECK_GROUPS = {
    "classification": "classification",
    "qemu-shape": "qemu-shape",
    "cagent-order": "cagent-order",
    "testcases": "testcases",
    "judge": "judge",
    "buildstorm-after": "buildstorm-after",
    "termination": "termination",
    "panics": "panics",
}


def check(results, group, ok, message):
    results.append((group, bool(ok), message))


def metadata_dict(metadata_path):
    data = {}
    with open(metadata_path, "r", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if "=" in line:
                key, _, value = line.partition("=")
                data[key.strip()] = value.strip()
    return data


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--serial", required=True)
    parser.add_argument("--metadata", required=True)
    parser.add_argument("--arch", required=True, choices=["rv", "la"])
    parser.add_argument("--qemu-status", required=True)
    parser.add_argument("--judge", default=DEFAULT_JUDGE)
    parser.add_argument("--termination-reason", default=None)
    args = parser.parse_args()

    results = []

    with open(args.serial, "r", encoding="utf-8", errors="replace") as fh:
        serial = fh.read()
    lines = serial.splitlines()

    # ---- classification ----
    meta = metadata_dict(args.metadata)
    classification = meta.get("CLASSIFICATION", "")
    check(
        results,
        "classification",
        "oj-shape-diagnostic" in classification,
        f"metadata CLASSIFICATION='{classification}' must contain oj-shape-diagnostic",
    )

    # ---- QEMU OJ shape from the recorded command ----
    qemu_cmd = meta.get("QEMU_CMD", "")
    if args.arch == "rv":
        shape_ok = "-m 16G" in qemu_cmd and "-smp 8" in qemu_cmd
        shape_note = "RV OJ shape: -m 16G -smp 8"
    else:
        shape_ok = "-m 36G" in qemu_cmd and "-smp 12" in qemu_cmd
        shape_note = "LA OJ shape: -m 36G -smp 12"
    shape_ok = shape_ok and "-snapshot" not in qemu_cmd
    check(
        results,
        "qemu-shape",
        shape_ok,
        f"{shape_note}, no -snapshot; recorded QEMU_CMD: {qemu_cmd or '<missing>'}",
    )

    # ---- CAgent strictly before BuildStorm ----
    start_cagent = next(
        (i for i, ln in enumerate(lines) if "OS COMP TEST GROUP START cagent" in ln), None
    )
    start_buildstorm = next(
        (i for i, ln in enumerate(lines) if "OS COMP TEST GROUP START buildstorm" in ln), None
    )
    end_cagent = next(
        (i for i, ln in enumerate(lines) if "OS COMP TEST GROUP END cagent" in ln), None
    )
    if start_cagent is None:
        check(results, "cagent-order", False, "no 'OS COMP TEST GROUP START cagent' line")
    elif start_buildstorm is None:
        check(results, "cagent-order", False, "no 'OS COMP TEST GROUP START buildstorm' line")
    else:
        check(
            results,
            "cagent-order",
            start_cagent < start_buildstorm,
            f"CAgent START (line {start_cagent + 1}) must precede BuildStorm START "
            f"(line {start_buildstorm + 1})",
        )
    check(
        results,
        "cagent-order",
        end_cagent is not None and (start_cagent is None or end_cagent > start_cagent),
        "CAgent END line present after CAgent START"
        if end_cagent is not None and (start_cagent is None or end_cagent > start_cagent)
        else "missing CAgent END line (or END before START)",
    )

    # ---- ten testcase names, exactly once each, all pass ----
    record_re = re.compile(r"testcase\s+cagent\s+(\S+)\s+(pass|reject)\s+(\d+)")
    records = {}
    foreign = []
    for m in record_re.finditer(serial):
        name, status, elapsed = m.groups()
        if name not in TESTS:
            foreign.append(name)
            continue
        records.setdefault(name, []).append((status, elapsed))
    missing = [n for n in TESTS if n not in records]
    duplicated = [n for n, recs in records.items() if len(recs) != 1]
    rejected = [n for n, recs in records.items() if any(s == "reject" for s, _ in recs)]
    tc_ok = not missing and not duplicated and not rejected and not foreign
    tc_note = (
        f"testcases: {len(records)}/10 recorded, "
        f"missing={missing or 'none'}, duplicated={duplicated or 'none'}, "
        f"rejected={rejected or 'none'}, foreign={foreign or 'none'}"
    )
    check(results, "testcases", tc_ok, tc_note)

    # ---- initproc code 0 for the cagent group ----
    group_exit = re.search(r"initproc watchdog: group cagent\S* finished in \d+s \(exited, code 0\)", serial)
    check(
        results,
        "cagent-order",
        group_exit is not None,
        "initproc reports 'group cagent... finished in Xs (exited, code 0)'"
        if group_exit else "initproc cagent group did not report (exited, code 0)",
    )

    # ---- reference judge 10/10 ----
    try:
        proc = subprocess.run(
            [sys.executable, args.judge],
            input=serial,
            capture_output=True,
            text=True,
            timeout=30,
        )
        judge_ok = proc.returncode == 0
        judge_note = ""
        if judge_ok:
            try:
                records_json = json.loads(proc.stdout)
            except json.JSONDecodeError:
                judge_ok = False
                judge_note = "judge output is not JSON"
        if judge_ok:
            passed = sum(1 for r in records_json if r.get("pass") == 1)
            judge_ok = len(records_json) == 10 and passed == 10
            judge_note = f"reference judge: {passed}/10 passed"
    except (OSError, subprocess.TimeoutExpired) as exc:
        judge_ok = False
        judge_note = f"judge invocation failed: {exc}"
    check(results, "judge", judge_ok, judge_note or "reference judge did not run")

    # ---- BuildStorm toolchain + minibuild still pass after CAgent ----
    # OJ image marker family: TOOLCHAIN_RESULT/MINIBUILD_RESULT; pinned local
    # images: BUILDSTORM_TOOLCHAIN/BUILDSTORM_MINIBUILD. Either family passes.
    toolchain_ok = "TOOLCHAIN_RESULT status=OK" in serial or "BUILDSTORM_TOOLCHAIN ok" in serial
    minibuild_ok = "MINIBUILD_RESULT status=OK" in serial or "BUILDSTORM_MINIBUILD ok" in serial
    check(
        results,
        "buildstorm-after",
        toolchain_ok and minibuild_ok,
        f"TOOLCHAIN_RESULT status=OK or BUILDSTORM_TOOLCHAIN ok present: {toolchain_ok}; "
        f"MINIBUILD_RESULT status=OK or BUILDSTORM_MINIBUILD ok present: {minibuild_ok}",
    )
    begin_seen = "BUILDSTORM_BEGIN mode=multi" in serial
    if args.arch == "rv":
        check(
            results,
            "buildstorm-after",
            begin_seen,
            "RV must enter the timed build (BUILDSTORM_BEGIN mode=multi)",
        )
    else:
        check(results, "buildstorm-after", True, f"BUILDSTORM_BEGIN seen: {begin_seen} (LA record-only)")

    # ---- zero kernel panics / EXEC-SLOT markers ----
    panic_re = re.compile(r"panic:|EXEC-SLOT-")
    panic_hits = [ln for ln in lines if panic_re.search(ln)]
    check(
        results,
        "panics",
        not panic_hits,
        f"zero panic:/EXEC-SLOT- lines in serial (found {len(panic_hits)})",
    )

    # ---- termination ----
    try:
        with open(args.qemu_status, "r", encoding="utf-8", errors="replace") as fh:
            qemu_status = fh.read().strip()
    except OSError:
        qemu_status = "<missing>"
    if qemu_status == "0":
        term_ok = True
        term_note = "qemu-status 0 (clean shutdown)"
    elif qemu_status == "143":
        reason = "<none>"
        if args.termination_reason:
            try:
                with open(args.termination_reason, "r", encoding="utf-8") as fh:
                    reason = fh.read().strip()
            except OSError:
                reason = "<unreadable>"
        term_ok = reason.startswith("required-evidence")
        term_note = f"qemu-status 143 (host stop after required evidence; reason={reason})"
    else:
        term_ok = False
        term_note = f"qemu-status '{qemu_status}' (must be 0 or 143)"
    check(results, "termination", term_ok, term_note)

    # ---- report ----
    failed = [r for r in results if not r[1]]
    for group, ok, message in results:
        print(f"[{'PASS' if ok else 'FAIL'}] {group}: {message}")
    if failed:
        print("VERDICT: RED")
        return 1
    print("VERDICT: GREEN")
    return 0


if __name__ == "__main__":
    sys.exit(main())
