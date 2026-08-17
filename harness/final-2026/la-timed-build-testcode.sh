#!/bin/sh
# C15 branch-4 focused testcode: run ONLY the BuildStorm timed build
# (tg-xtask arceos build for loongarch64) with the official pipe-to-tee
# chain, to reproduce the rustc `output.write` assertion abort without the
# cagent/toolchain/minibuild/tg-xtask-pre-build phases (~3x faster than the
# OJ shape).  The abort fires on rustc's final JSON artifacts write hitting
# a full pipe in the cargo -> tee chain.

echo "#### OS COMP TEST GROUP START buildstorm ####"

export PATH=/root/.cargo/bin:/usr/local/bin:/usr/bin:/bin:/sbin:/usr/sbin
export HOME=/root RUSTUP_HOME=/root/.rustup CARGO_HOME=/root/.cargo
export RUSTUP_TOOLCHAIN=nightly-2026-05-28
export CARGO_NET_OFFLINE=true

cd /work/tgoskits 2>/dev/null || {
    echo "BUILDSTORM_COMPILE mode=multi ok=false rc=1 bytes=0 arch=loongarch64"
    echo "#### OS COMP TEST GROUP END buildstorm ####"
    exit 1
}

echo "----- build arceos-helloworld (timed, arch=loongarch64) -----"
echo "BUILDSTORM_BEGIN mode=multi"
{ timeout 14400 cargo xtask arceos build -p arceos-helloworld --arch loongarch64 2>&1; \
  echo $? > /work/.build.rc; } | tee /work/buildstorm.build.out
RC=$(cat /work/.build.rc 2>/dev/null || echo 1); rm -f /work/.build.rc

if [ "$RC" -eq 0 ]; then
    echo "BUILDSTORM_COMPILE mode=multi ok=true rc=$RC arch=loongarch64"
else
    echo "BUILDSTORM_COMPILE mode=multi ok=false rc=$RC arch=loongarch64"
    echo "----- buildstorm.build.out tail -----"
    tail -25 /work/buildstorm.build.out 2>/dev/null
fi

echo "#### OS COMP TEST GROUP END buildstorm ####"
sync
exit 0
