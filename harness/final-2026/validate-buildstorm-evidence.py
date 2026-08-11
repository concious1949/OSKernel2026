#!/usr/bin/env python3
"""Validate captured BuildStorm evidence without modifying it."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import sys
from pathlib import Path


OFFICIAL_HEAD = "b5ec6ef8497e1818cbdec3b54bb722f036e57972"
OFFICIAL_TREE = "48bf203392eff13d85e7ad51674be4e615c4c2f1"
MIN_BUILD_ARTIFACT_BYTES = 500_000

# Docker 29's containerd image store reports the manifest digest as .Id;
# the classic store reported the config digest. Both are pinned.
PINNED_CONTAINER_IDS = frozenset({
    "sha256:8d501be54f4d8391d53037ef4d0dba7463115d1ea796c8f157d5d07a87af8d58",
    "sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac",
})

ARCHES = {
    "rv": {
        "guest_arch": "riscv64",
        "elf_machine": 243,
        "elf_machine_name": "RISC-V",
        "qemu_name": "qemu-system-riscv64",
        "qemu_sha256": "bd581e3b0ff247d36c6d2cc36b60d677f1d8833188ef248cf77f04d2e4ad21d9",
        "image_sha256": "d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c",
    },
    "la": {
        "guest_arch": "loongarch64",
        "elf_machine": 258,
        "elf_machine_name": "LoongArch",
        "qemu_name": "qemu-system-loongarch64",
        "qemu_sha256": "6715f6cea3aead8373ed957cbc016ecf4a3b355e1d9d8cb80a6dc4bfc4347d9c",
        "image_sha256": "d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5",
    },
}

JUDGE_ITEMS = (
    "buildstorm env toolchain",
    "buildstorm env minibuild",
    "buildstorm compile ok",
    "buildstorm compile time",
)

FATAL_PATTERNS = (
    ("STR_SENTINEL", re.compile(r"\bSTR_SENTINEL\b", re.IGNORECASE)),
    ("TargetTuple", re.compile(r"\bTargetTuple\b", re.IGNORECASE)),
    ("Rust panic", re.compile(r"\bpanicked at\b|panic:\s*['\"]", re.IGNORECASE)),
    ("kernel panic", re.compile(r"\bkernel panic\b", re.IGNORECASE)),
    ("compiler panic", re.compile(r"\bcompiler unexpectedly panicked\b", re.IGNORECASE)),
    ("fatal runtime error", re.compile(r"\bfatal runtime error\b", re.IGNORECASE)),
)


class Validator:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.notes: list[str] = []

    def require(self, condition: bool, message: str) -> None:
        if not condition:
            self.errors.append(message)


def read_text(validator: Validator, path: Path, label: str) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError as error:
        validator.errors.append(f"missing or unreadable {label}: {path} ({error})")
        return ""


def parse_metadata(validator: Validator, text: str) -> dict[str, str]:
    metadata: dict[str, str] = {}
    for raw_line in text.splitlines():
        key, separator, value = raw_line.partition("=")
        if not separator or not key:
            continue
        if key in metadata:
            validator.errors.append(f"run metadata repeats {key}")
            continue
        metadata[key] = value
    return metadata


def parse_last_compile_record(serial: str) -> dict[str, str] | None:
    record: dict[str, str] | None = None
    for line in serial.splitlines():
        marker_offset = line.find("BUILDSTORM_COMPILE ")
        if marker_offset < 0:
            continue
        fields = line[marker_offset + len("BUILDSTORM_COMPILE ") :].split()
        candidate: dict[str, str] = {}
        for field in fields:
            key, separator, value = field.partition("=")
            if not separator or not key or not value:
                candidate = {}
                break
            candidate[key] = value
        if candidate:
            record = candidate
    return record


def parse_int(validator: Validator, value: str | None, label: str) -> int | None:
    try:
        parsed = int(value or "")
    except ValueError:
        validator.errors.append(f"{label} is not an integer: {value!r}")
        return None
    return parsed


def parse_nonnegative_float(validator: Validator, value: str | None, label: str) -> float | None:
    try:
        parsed = float(value or "")
    except ValueError:
        validator.errors.append(f"{label} is not a number: {value!r}")
        return None
    if not math.isfinite(parsed) or parsed < 0:
        validator.errors.append(f"{label} is not a finite non-negative number: {value!r}")
        return None
    return parsed


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def validate_qemu_status(validator: Validator, evidence_dir: Path) -> None:
    text = read_text(validator, evidence_dir / "qemu-status.txt", "qemu status")
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    validator.require(len(lines) == 1, "qemu status must contain exactly one value")
    if len(lines) != 1:
        return
    status = parse_int(validator, lines[0], "qemu status")
    if status is not None:
        validator.require(status == 0, f"QEMU status is {status}, expected 0")


def validate_metadata(
    validator: Validator, metadata: dict[str, str], arch: str, serial: str
) -> None:
    expected = ARCHES[arch]
    required = {
        "OFFICIAL_SOURCE_HEAD": OFFICIAL_HEAD,
        "OFFICIAL_SOURCE_TREE": OFFICIAL_TREE,
        "OFFICIAL_ARCH": arch,
        "OFFICIAL_RUN_KIND": "official",
        "OFFICIAL_MEMORY": "8G",
        "OFFICIAL_SMP": "8",
        "OFFICIAL_PLATFORM_TOTAL_TIMEOUT_SECONDS": "3000",
        "OFFICIAL_HOST_TIMEOUT_SECONDS": "3000",
    }
    for key, value in required.items():
        validator.require(metadata.get(key) == value, f"run metadata {key} must be {value!r}")

    image_sha = metadata.get("OFFICIAL_IMAGE_SHA256", "")
    validator.require(
        image_sha == expected["image_sha256"],
        f"run metadata OFFICIAL_IMAGE_SHA256 {image_sha!r} does not match the pinned {arch} image",
    )
    kernel_sha = metadata.get("OFFICIAL_KERNEL_SHA256", "")
    validator.require(
        re.fullmatch(r"[0-9a-f]{64}", kernel_sha) is not None,
        "run metadata OFFICIAL_KERNEL_SHA256 must be a 64-hex SHA-256",
    )

    container_id = metadata.get("OFFICIAL_CONTAINER_ID", "")
    validator.require(
        container_id in PINNED_CONTAINER_IDS,
        f"run metadata contest container ID {container_id!r} is not pinned",
    )
    qemu_version = metadata.get("OFFICIAL_QEMU_VERSION", "")
    validator.require("9.2.1" in qemu_version, "run metadata does not attest QEMU 9.2.1")
    qemu_sha = metadata.get("OFFICIAL_QEMU_SHA256", "")
    validator.require(
        qemu_sha == expected["qemu_sha256"],
        f"run metadata QEMU SHA256 {qemu_sha!r} does not match the pinned {expected['qemu_name']}",
    )
    qemu_command = metadata.get("OFFICIAL_QEMU_COMMAND", "")
    validator.require("-snapshot" in qemu_command, "QEMU command is missing -snapshot")
    validator.require("-m 8G" in qemu_command, "QEMU command is missing -m 8G")
    validator.require("-smp 8" in qemu_command, "QEMU command is missing -smp 8")
    validator.require(
        expected["qemu_name"] in qemu_command,
        f"QEMU command does not name {expected['qemu_name']}",
    )

    host_termination = metadata.get("OFFICIAL_HOST_TERMINATION")
    validator.require(
        host_termination in (None, "none"),
        "run metadata records a host termination",
    )

    if re.search(
        r"qemu-system-[^\s:]+:\s+terminating on signal\s+\d+", serial, re.IGNORECASE
    ):
        validator.errors.append("serial log records QEMU termination by a host signal")


def validate_no_host_termination(validator: Validator, evidence_dir: Path) -> None:
    marker = evidence_dir / "host-termination.txt"
    if marker.exists():
        validator.errors.append(f"host termination marker is present: {marker}")


def validate_serial(validator: Validator, serial: str, arch: str) -> None:
    expected = ARCHES[arch]
    for label, pattern in FATAL_PATTERNS:
        if pattern.search(serial):
            validator.errors.append(f"serial log contains fatal signature: {label}")

    toolchain = re.findall(r"(?m)^BUILDSTORM_TOOLCHAIN\s+(ok|fail)\b", serial)
    minibuild = re.findall(r"(?m)^BUILDSTORM_MINIBUILD\s+(ok|fail)\b", serial)
    validator.require(toolchain and toolchain[-1] == "ok", "missing or red BUILDSTORM_TOOLCHAIN marker")
    validator.require(minibuild and minibuild[-1] == "ok", "missing or red BUILDSTORM_MINIBUILD marker")

    compile_record = parse_last_compile_record(serial)
    validator.require(compile_record is not None, "missing parseable BUILDSTORM_COMPILE marker")
    if compile_record is not None:
        validator.require(compile_record.get("mode") == "multi", "BUILDSTORM_COMPILE mode is not multi")
        validator.require(compile_record.get("ok") == "true", "BUILDSTORM_COMPILE is not ok=true")
        validator.require(
            compile_record.get("arch") == expected["guest_arch"],
            f"BUILDSTORM_COMPILE arch is not {expected['guest_arch']}",
        )
        artifact_bytes = parse_int(validator, compile_record.get("bytes"), "BUILDSTORM_COMPILE bytes")
        if artifact_bytes is not None:
            validator.require(
                artifact_bytes >= MIN_BUILD_ARTIFACT_BYTES,
                f"BuildStorm artifact is {artifact_bytes} bytes, below {MIN_BUILD_ARTIFACT_BYTES}",
            )
        cores = parse_int(validator, compile_record.get("cores"), "BUILDSTORM_COMPILE cores")
        if cores is not None:
            validator.require(cores == 8, f"BuildStorm guest saw {cores} cores, expected 8")
        parse_nonnegative_float(validator, compile_record.get("elapsed_s"), "BUILDSTORM_COMPILE elapsed_s")

    start_match = re.search(
        r"(?m)^#### OS COMP TEST GROUP START (?P<group>buildstorm(?:-glibc)?) ####\r?$",
        serial,
    )
    group_name = start_match.group("group") if start_match else None
    end_match = (
        re.search(
            rf"(?m)^#### OS COMP TEST GROUP END {re.escape(group_name)} ####\r?$",
            serial,
        )
        if group_name
        else None
    )
    finished = (
        list(
            re.finditer(
                rf"initproc watchdog: group {re.escape(group_name)} finished .*\(exited, code 0\)",
                serial,
            )
        )
        if group_name
        else []
    )
    start = start_match.start() if start_match else -1
    end = end_match.start() if end_match else -1
    validator.require(start_match is not None, "missing BuildStorm group start marker")
    validator.require(end_match is not None, "missing BuildStorm group end marker")
    validator.require(bool(finished), "missing normal BuildStorm group completion")
    if start >= 0 and end >= 0:
        validator.require(start < end, "BuildStorm group end precedes its start")
    if finished:
        final_finished = finished[-1]
        validator.require(end >= 0 and end < final_finished.start(), "BuildStorm group did not end before completion")
        shutdown = list(re.finditer(r"Shutting down\.\.\.", serial))
        validator.require(
            bool(shutdown) and shutdown[-1].start() > final_finished.end(),
            "missing normal guest shutdown after BuildStorm completion",
        )
    else:
        validator.require(False, "missing normal guest shutdown after BuildStorm completion")


def validate_judge(validator: Validator, evidence_dir: Path) -> None:
    text = read_text(validator, evidence_dir / "buildstorm-judge.json", "BuildStorm judge JSON")
    try:
        results = json.loads(text)
    except json.JSONDecodeError as error:
        validator.errors.append(f"invalid BuildStorm judge JSON: {error}")
        return
    if not isinstance(results, list):
        validator.errors.append("BuildStorm judge JSON must be a list")
        return

    by_name: dict[str, object] = {}
    for item in results:
        if not isinstance(item, dict) or not isinstance(item.get("name"), str):
            validator.errors.append("BuildStorm judge JSON contains an invalid record")
            continue
        name = item["name"]
        if name in by_name:
            validator.errors.append(f"BuildStorm judge JSON repeats {name!r}")
            continue
        by_name[name] = item

    validator.require(len(results) == len(JUDGE_ITEMS), "BuildStorm judge must contain exactly four records")
    for name in JUDGE_ITEMS:
        item = by_name.get(name)
        if not isinstance(item, dict):
            validator.errors.append(f"BuildStorm judge is missing {name!r}")
            continue
        validator.require(item.get("pass") == 1, f"BuildStorm judge is red for {name!r}")
        validator.require(item.get("total") == 1, f"BuildStorm judge total is not 1 for {name!r}")


def validate_kernel(validator: Validator, kernel: Path, metadata: dict[str, str], arch: str) -> None:
    expected = ARCHES[arch]
    try:
        size = kernel.stat().st_size
        header = kernel.read_bytes()[:64]
    except OSError as error:
        validator.errors.append(f"kernel ELF is unreadable: {kernel} ({error})")
        return

    validator.require(size > 0, "kernel ELF is empty")
    validator.require(header[:4] == b"\x7fELF", "kernel artifact is not an ELF file")
    validator.require(len(header) >= 20, "kernel ELF header is too short")
    if len(header) >= 20 and header[:4] == b"\x7fELF":
        validator.require(header[4] == 2, "kernel ELF is not ELF64")
        validator.require(header[5] == 1, "kernel ELF is not little-endian")
        machine = int.from_bytes(header[18:20], "little")
        validator.require(
            machine == expected["elf_machine"],
            f"kernel ELF machine is {machine}, expected {expected['elf_machine_name']}",
        )

    try:
        actual_hash = sha256_file(kernel)
    except OSError as error:
        validator.errors.append(f"kernel ELF cannot be hashed: {kernel} ({error})")
        return
    validator.require(
        metadata.get("OFFICIAL_KERNEL_SHA256") == actual_hash,
        "kernel ELF SHA-256 does not match run metadata",
    )
    validator.notes.append(f"kernel={kernel} bytes={size} sha256={actual_hash}")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Validate captured official BuildStorm replay evidence."
    )
    parser.add_argument("--arch", choices=sorted(ARCHES), required=True)
    parser.add_argument("--evidence-dir", type=Path, required=True)
    parser.add_argument("--kernel", type=Path, required=True)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    validator = Validator()
    evidence_dir = args.evidence_dir
    serial = read_text(validator, evidence_dir / "serial.log", "serial log")
    metadata = parse_metadata(
        validator,
        read_text(validator, evidence_dir / "run-metadata.txt", "run metadata"),
    )

    validate_qemu_status(validator, evidence_dir)
    validate_metadata(validator, metadata, args.arch, serial)
    validate_no_host_termination(validator, evidence_dir)
    validate_serial(validator, serial, args.arch)
    validate_judge(validator, evidence_dir)
    validate_kernel(validator, args.kernel, metadata, args.arch)

    if validator.errors:
        print("FAIL: BuildStorm evidence rejected")
        for error in validator.errors:
            print(f"- {error}")
        return 1

    print("PASS: BuildStorm evidence accepted")
    for note in validator.notes:
        print(note)
    return 0


if __name__ == "__main__":
    sys.exit(main())
