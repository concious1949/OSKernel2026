#!/usr/bin/env bash

HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${HARNESS_DIR}/.." && pwd)"

TEST_GROUP="${TEST_GROUP:-basic}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-60}"
MEM="${MEM:-1G}"
SMP="${SMP:-1}"
KEEP_TEST_IMAGE="${KEEP_TEST_IMAGE:-1}"

CLEANUP_PATHS=()

cleanup_harness() {
  if ((${#CLEANUP_PATHS[@]})); then
    rm -rf "${CLEANUP_PATHS[@]}"
  fi
}
trap cleanup_harness EXIT

fail() {
  local code="$1"
  shift
  echo "FAIL: $*" >&2
  exit "${code}"
}

need_command() {
  local command_name="$1"
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    fail 3 "${command_name} was not found. Run this harness inside zhouzhouyi/os-contest:20260510."
  fi
}

check_kernel() {
  local kernel="$1"
  local artifact="$2"
  if [[ ! -f "${kernel}" ]]; then
    fail 2 "${kernel} does not exist. Run make all first; do not create placeholder ${artifact} files."
  fi
}

qemu_version_note() {
  local qemu_bin="$1"
  local version
  version="$("${qemu_bin}" --version | sed -n '1p')"
  echo "INFO: ${version}" >&2
  if [[ "${version}" != *"9.2.1"* ]]; then
    echo "WARN: contest README records QEMU 9.2.1; this executable differs." >&2
  fi
}

default_testcase_dir() {
  local arch="$1"
  case "${arch}" in
    rv) echo "${ROOT_DIR}/.m0-baselines/ByteOS/tools/testcase-riscv64" ;;
    la) echo "${ROOT_DIR}/.m0-baselines/ByteOS/tools/testcase-loongarch64" ;;
    *) fail 2 "unknown harness architecture ${arch}" ;;
  esac
}

build_basic_test_image() {
  local arch="$1"
  local image="${2:-}"
  local testcase_dir="${TESTCASE_DIR:-$(default_testcase_dir "${arch}")}"
  local script="${ROOT_DIR}/contest_capture/raw/github/scripts/basic/basic_testcode.sh"

  [[ -d "${testcase_dir}" ]] || fail 2 "no TEST_IMAGE was provided and ${testcase_dir} is missing."
  [[ -f "${testcase_dir}/busybox" ]] || fail 2 "${testcase_dir}/busybox is missing."
  [[ -d "${testcase_dir}/basic" ]] || fail 2 "${testcase_dir}/basic is missing."
  [[ -f "${script}" ]] || fail 2 "${script} is missing."

  need_command mkfs.ext4

  local staging image_mb
  staging="$(mktemp -d)"
  if [[ -z "${image}" ]]; then
    image="$(mktemp "${TMPDIR:-/tmp}/oskernel-${arch}-basic.XXXXXX.img")"
  fi
  image_mb="${TEST_IMAGE_MB:-96}"
  CLEANUP_PATHS+=("${staging}")
  if [[ "${KEEP_TEST_IMAGE}" != "1" ]]; then
    CLEANUP_PATHS+=("${image}")
  fi

  mkdir -p "${staging}/rootfs"
  cp -a "${testcase_dir}/busybox" "${staging}/rootfs/"
  cp -a "${testcase_dir}/basic" "${staging}/rootfs/"
  if [[ -f "${testcase_dir}/libc.so" ]]; then
    cp -a "${testcase_dir}/libc.so" "${staging}/rootfs/"
  fi
  if [[ -d "${testcase_dir}/bin" ]]; then
    cp -a "${testcase_dir}/bin" "${staging}/rootfs/"
  fi
  sed -i '/^cd basic$/d' "${staging}/rootfs/basic/run-all.sh"
  cp "${script}" "${staging}/rootfs/basic_testcode.sh"
  chmod +x "${staging}/rootfs/basic_testcode.sh"
  find "${staging}/rootfs" -name '._*' -delete

  rm -f "${image}"
  dd if=/dev/zero of="${image}" bs=1M count="${image_mb}" >/dev/null 2>&1
  mkfs.ext4 -q -b 4096 -F -O ^metadata_csum_seed -d "${staging}/rootfs" "${image}"
  echo "${image}"
}

oj_image_path() {
  local arch="$1"
  case "${arch}" in
    rv) echo "${ROOT_DIR}/sdcard-rv.img" ;;
    la) echo "${ROOT_DIR}/sdcard-la.img" ;;
    *) fail 2 "unknown harness architecture ${arch}" ;;
  esac
}

resolve_test_image() {
  local arch="$1"
  if [[ -n "${TEST_IMAGE:-}" ]]; then
    [[ -f "${TEST_IMAGE}" ]] || fail 2 "TEST_IMAGE=${TEST_IMAGE} does not exist."
    echo "${TEST_IMAGE}"
    return
  fi

  if [[ "${TEST_GROUP}" != "basic" ]]; then
    fail 2 "automatic image creation only supports TEST_GROUP=basic; set TEST_IMAGE for ${TEST_GROUP}."
  fi

  build_basic_test_image "${arch}" "$(oj_image_path "${arch}")"
}

print_qemu_command() {
  printf 'INFO: QEMU command:' >&2
  printf ' %q' "$@" >&2
  printf '\n' >&2
}

check_basic_output() {
  local output_file="$1"
  local qemu_status="$2"
  local arch_name="$3"

  if [[ "${qemu_status}" -eq 124 ]]; then
    fail 6 "${arch_name} QEMU timed out after ${TIMEOUT_SECONDS}s."
  fi
  if [[ "${qemu_status}" -ne 0 ]]; then
    fail 6 "${arch_name} QEMU exited with status ${qemu_status}."
  fi

  grep -Fq '#### OS COMP TEST GROUP START basic ####' "${output_file}" \
    || fail 4 "${arch_name} output is missing the basic START marker."
  grep -Fq '#### OS COMP TEST GROUP END basic ####' "${output_file}" \
    || fail 4 "${arch_name} output is missing the basic END marker."

  if grep -Eiq 'panic|panicked|Assert Fatal|unknown command|could not be run|No basic_testcode|not found|FAIL| test .* fail' "${output_file}"; then
    fail 5 "${arch_name} output contains a failure signal."
  fi

  local missing=0
  local test_case
  local cases=(
    brk chdir clone close dup2 dup execve exit fork fstat getcwd getdents
    getpid getppid gettimeofday mkdir_ mmap mount munmap openat open pipe
    read times umount uname unlink wait waitpid write yield
  )

  for test_case in "${cases[@]}"; do
    if ! grep -Fq "Testing ${test_case} :" "${output_file}"; then
      echo "FAIL: missing basic case line: Testing ${test_case} :" >&2
      missing=1
    fi
  done

  if [[ "${missing}" -ne 0 ]]; then
    fail 5 "${arch_name} basic group did not print all expected pass/case lines."
  fi

  echo "PASS: ${arch_name} basic markers and case lines found"
}
