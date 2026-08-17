#!/bin/sh
export PATH=/root/.cargo/bin:/usr/local/bin:/usr/bin:/bin:/sbin:/usr/sbin
export HOME=/root RUSTUP_HOME=/root/.rustup CARGO_HOME=/root/.cargo
export RUSTUP_TOOLCHAIN=nightly-2026-05-28
export CARGO_NET_OFFLINE=true
echo '#### OS COMP TEST GROUP START buildstorm ####'
R=$(find /root/.rustup -name 'libstd-*.rlib' 2>/dev/null | head -1)
echo "rlib=$R"
cp "$R" /tmp/p.rlib
cd /tmp
/root/.cargo/bin/rust-ar t /tmp/p.rlib > /tmp/t.txt 2>&1
echo "ar-t exit=$? lines=$(wc -l < /tmp/t.txt 2>/dev/null)"
/root/.cargo/bin/rust-ar rcs /tmp/out.rlib /tmp/p.rlib
echo "ar-rcs exit=$?"
ls -la /tmp/out.rlib 2>&1
echo '#### OS COMP TEST GROUP END buildstorm ####'
exit 0
