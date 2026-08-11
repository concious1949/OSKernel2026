#!/bin/sh
# Streamlined diagnostic: skip large file reads, focus on toolchain.
set +e

mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null
mount -t devtmpfs devtmpfs /dev 2>/dev/null

export PATH=/root/.cargo/bin:/usr/local/bin:/usr/bin:/bin:/sbin:/usr/sbin
export HOME=/root RUSTUP_HOME=/root/.rustup CARGO_HOME=/root/.cargo
export RUSTUP_TOOLCHAIN=nightly-2026-05-28
export CARGO_NET_OFFLINE=true

TOOLCHAIN_DIR="/root/.rustup/toolchains/nightly-2026-05-28-loongarch64-unknown-linux-gnu"
TIMEOUT=60

run_cmd() {
    label="$1"; shift
    echo "DIAG_BEGIN ${label}"
    timeout "${TIMEOUT}" "$@"
    rc=$?
    echo "DIAG_END ${label} rc=${rc}"
}

echo "===== TOOLCHAIN DIAG START ====="
echo "DIAG_INFO PATH=${PATH}"
echo ""

# Step 1: Check directory structure
echo "=== Step 1: Check toolchain directory ==="
ls -la /root/.cargo/bin/ 2>/dev/null | head -20
echo "---"
ls -la "${TOOLCHAIN_DIR}/bin/" 2>/dev/null | head -10
echo ""

# Step 2: rustup --version
echo "=== Step 2: rustup --version ==="
run_cmd "rustup_version" /root/.cargo/bin/rustup --version
echo ""

# Step 3: rustc --version (via proxy)
echo "=== Step 3: rustc --version ==="
run_cmd "rustc_version" /root/.cargo/bin/rustc --version
echo ""

# Step 4: cargo --version (via proxy)
echo "=== Step 4: cargo --version ==="
run_cmd "cargo_version" /root/.cargo/bin/cargo --version
echo ""

# Step 5: Direct toolchain rustc
echo "=== Step 5: direct rustc --version ==="
if [ -x "${TOOLCHAIN_DIR}/bin/rustc" ]; then
    run_cmd "direct_rustc" "${TOOLCHAIN_DIR}/bin/rustc" --version
else
    echo "DIAG_SKIP direct_rustc: not found"
fi
echo ""

# Step 6: Direct toolchain cargo
echo "=== Step 6: direct cargo --version ==="
if [ -x "${TOOLCHAIN_DIR}/bin/cargo" ]; then
    run_cmd "direct_cargo" "${TOOLCHAIN_DIR}/bin/cargo" --version
else
    echo "DIAG_SKIP direct_cargo: not found"
fi
echo ""

# Step 7: cargo new
echo "=== Step 7: cargo new ==="
rm -rf /tmp/minibuild
run_cmd "cargo_new" cargo new --vcs none /tmp/minibuild
ls -la /tmp/minibuild/ 2>/dev/null
echo ""

# Step 8: cargo build in minibuild
echo "=== Step 8: cargo build ==="
if [ -f /tmp/minibuild/Cargo.toml ]; then
    ( cd /tmp/minibuild && run_cmd "cargo_build" cargo build )
    ls -la /tmp/minibuild/target/debug/ 2>/dev/null
    if [ -x /tmp/minibuild/target/debug/minibuild ]; then
        run_cmd "minibuild_run" /tmp/minibuild/target/debug/minibuild
    fi
else
    echo "DIAG_SKIP cargo_build: no Cargo.toml"
fi
echo ""

echo "===== TOOLCHAIN DIAG END ====="
sync
