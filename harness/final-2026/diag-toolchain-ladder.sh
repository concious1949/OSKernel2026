#!/bin/sh
# Diagnostic ladder: isolate each toolchain step with begin/end markers,
# exit codes, and independent timeouts.
# Runs INSIDE the guest on the kernel under test.
# Do not modify the official BuildStorm script.

set +e

mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null
mount -t devtmpfs devtmpfs /dev 2>/dev/null

export PATH=/root/.cargo/bin:/usr/local/bin:/usr/bin:/bin:/sbin:/usr/sbin
export HOME=/root RUSTUP_HOME=/root/.rustup CARGO_HOME=/root/.cargo
export RUSTUP_TOOLCHAIN=nightly-2026-05-28
export CARGO_NET_OFFLINE=true

TOOLCHAIN_DIR="/root/.rustup/toolchains/nightly-2026-05-28-loongarch64-unknown-linux-gnu"
CUSTOM_TIMEOUT="${CUSTOM_TIMEOUT:-30}"

run_with_timeout() {
    label="$1"; shift
    echo "DIAG_BEGIN ${label}"
    timeout "${CUSTOM_TIMEOUT}" "$@"
    rc=$?
    echo "DIAG_END ${label} rc=${rc}"
    return ${rc}
}

echo "===== DIAGNOSTIC LADDER START ====="
echo "DIAG_INFO PATH=${PATH}"
echo "DIAG_INFO HOME=${HOME}"
echo "DIAG_INFO TOOLCHAIN_DIR=${TOOLCHAIN_DIR}"
echo "DIAG_INFO uname=$(uname -m 2>/dev/null || echo unknown)"
echo "DIAG_INFO uptime=$(cut -d' ' -f1 /proc/uptime 2>/dev/null || echo 0)"
echo "DIAG_INFO pid=$$"
echo ""

# --- Step 0: File metadata ---
echo "===== STEP 0: File metadata ====="

for f in \
    /root/.cargo/bin/rustup \
    /root/.cargo/bin/rustc \
    /root/.cargo/bin/cargo \
    "${TOOLCHAIN_DIR}/bin/rustc" \
    "${TOOLCHAIN_DIR}/bin/cargo" \
    /lib64/ld-linux-loongarch-lp64d.so.1 \
    /lib/ld-linux-loongarch-lp64d.so.1 \
    /usr/lib64/ld-linux-loongarch-lp64d.so.1 \
    /usr/lib/ld-linux-loongarch-lp64d.so.1; do
    if [ -e "$f" ] || [ -L "$f" ]; then
        echo "DIAG_FILE path=$f"
        echo "DIAG_FILE readlink=$(readlink -f "$f" 2>/dev/null || readlink "$f" 2>/dev/null || echo 'no_readlink')"
        echo "DIAG_FILE stat=$(stat -c 'size=%s ino=%i dev=%D mode=%a' "$f" 2>/dev/null || echo 'stat_failed')"
        if [ -f "$f" ]; then
            echo "DIAG_FILE sha256=$(sha256sum "$f" 2>/dev/null | cut -d' ' -f1 || echo 'sha256_failed')"
            echo "DIAG_FILE file=$(file "$f" 2>/dev/null || echo 'file_failed')"
        fi
        if [ -L "$f" ]; then
            echo "DIAG_FILE symlink_target=$(ls -la "$f" 2>/dev/null | awk '{print $NF}' || echo 'unknown')"
        fi
        echo ""
    else
        echo "DIAG_FILE path=$f MISSING"
        echo ""
    fi
done

# Check if toolchain directory exists
if [ -d "${TOOLCHAIN_DIR}" ]; then
    echo "DIAG_TOOLCHAIN exists=yes"
    echo "DIAG_TOOLCHAIN ls=$(ls -la "${TOOLCHAIN_DIR}/bin/" 2>/dev/null | head -20)"
else
    echo "DIAG_TOOLCHAIN exists=no"
    # Try to find the actual toolchain directory
    echo "DIAG_TOOLCHAIN find=$(find /root/.rustup/toolchains -maxdepth 3 -type d 2>/dev/null | head -10)"
fi
echo ""

# --- Step 1: rustup proxy ---
echo "===== STEP 1: rustup proxy ====="
run_with_timeout "rustup_version" /root/.cargo/bin/rustup --version
echo ""

# --- Step 2: rustc via proxy ---
echo "===== STEP 2: rustc via rustup proxy ====="
run_with_timeout "rustc_proxy_version" /root/.cargo/bin/rustc --version
echo ""

# --- Step 3: cargo via proxy ---
echo "===== STEP 3: cargo via rustup proxy ====="
run_with_timeout "cargo_proxy_version" /root/.cargo/bin/cargo --version
echo ""

# --- Step 4: direct nightly rustc ---
echo "===== STEP 4: direct nightly rustc ====="
if [ -x "${TOOLCHAIN_DIR}/bin/rustc" ]; then
    run_with_timeout "nightly_rustc_version" "${TOOLCHAIN_DIR}/bin/rustc" --version
else
    echo "DIAG_SKIP nightly_rustc: binary not found or not executable"
fi
echo ""

# --- Step 5: direct nightly cargo ---
echo "===== STEP 5: direct nightly cargo ====="
if [ -x "${TOOLCHAIN_DIR}/bin/cargo" ]; then
    run_with_timeout "nightly_cargo_version" "${TOOLCHAIN_DIR}/bin/cargo" --version
else
    echo "DIAG_SKIP nightly_cargo: binary not found or not executable"
fi
echo ""

# --- Step 6: cargo new ---
echo "===== STEP 6: cargo new ====="
rm -rf /tmp/minibuild
run_with_timeout "cargo_new" cargo new --vcs none /tmp/minibuild
echo "DIAG_CARGO_NEW ls=$(ls -la /tmp/minibuild/ 2>/dev/null)"
echo ""

# --- Step 7: cargo build in minibuild ---
echo "===== STEP 7: cargo build (minibuild) ====="
if [ -f /tmp/minibuild/Cargo.toml ]; then
    ( cd /tmp/minibuild && run_with_timeout "cargo_build" cargo build )
    echo "DIAG_CARGO_BUILD ls=$(ls -la /tmp/minibuild/target/debug/ 2>/dev/null)"
    if [ -x /tmp/minibuild/target/debug/minibuild ]; then
        run_with_timeout "minibuild_run" /tmp/minibuild/target/debug/minibuild
    fi
else
    echo "DIAG_SKIP cargo_build: Cargo.toml not found"
fi
echo ""

# --- Step 8: simple shell checks ---
echo "===== STEP 8: shell sanity ====="
run_with_timeout "echo_test" echo "hello_shell"
run_with_timeout "which_rustc" which rustc
run_with_timeout "which_cargo" which cargo
echo ""

echo "===== DIAGNOSTIC LADDER END ====="
sync
