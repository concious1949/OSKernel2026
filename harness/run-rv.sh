#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL="${ROOT_DIR}/kernel-rv"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-20}"

if [[ ! -f "${KERNEL}" ]]; then
  cat >&2 <<EOF
FAIL: ${KERNEL} does not exist.

This is expected before a real baseline/minimal kernel is selected.
Do not create placeholder kernel-rv files to satisfy this check.
EOF
  exit 2
fi

if ! command -v qemu-system-riscv64 >/dev/null 2>&1; then
  cat >&2 <<EOF
FAIL: qemu-system-riscv64 was not found.

Run this harness inside the official contest Docker image:
  zhouzhouyi/os-contest:20260510
EOF
  exit 3
fi

OUTPUT_FILE="$(mktemp)"
trap 'rm -f "${OUTPUT_FILE}"' EXIT

set +e
timeout "${TIMEOUT_SECONDS}" \
  qemu-system-riscv64 \
    -machine virt \
    -kernel "${KERNEL}" \
    -m 128M \
    -nographic \
    -smp 1 \
    -bios default \
    -no-reboot \
  >"${OUTPUT_FILE}" 2>&1
status=$?
set -e

cat "${OUTPUT_FILE}"

if [[ ${status} -ne 0 ]]; then
  echo "FAIL: qemu exited with status ${status}" >&2
  exit "${status}"
fi

if ! grep -q '#### OS COMP TEST GROUP START' "${OUTPUT_FILE}"; then
  echo "FAIL: missing OS COMP TEST GROUP START marker" >&2
  exit 4
fi

if ! grep -q '#### OS COMP TEST GROUP END' "${OUTPUT_FILE}"; then
  echo "FAIL: missing OS COMP TEST GROUP END marker" >&2
  exit 5
fi

echo "PASS: RISC-V harness markers found"

