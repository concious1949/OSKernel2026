#!/usr/bin/env bash

set -euo pipefail

OFFICIAL_HEAD="b5ec6ef8497e1818cbdec3b54bb722f036e57972"
OFFICIAL_TREE="48bf203392eff13d85e7ad51674be4e615c4c2f1"
DEFAULT_ASSET_ROOT="/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8"

RV_ARCHIVE_SIZE=2138539618
RV_ARCHIVE_SHA256="cba87f43ae569bcf2b8e4614f75cec1bf51bedb2804626fe466fcce3861df6f1"
RV_IMAGE_SIZE=15032385536
RV_IMAGE_SHA256="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"
RV_TG_XTASK_SIZE=277827240
RV_TG_XTASK_SHA256="83a258aaf650a53af87c3755ec2dda55789c5320d9809ef8463878ab2a51b063"
LA_ARCHIVE_SIZE=2156749715
LA_ARCHIVE_SHA256="2c411447274fbd83505d2fac505a5d9e8ed8ff3bdfc3d2d6cbdb8f61ff7d90d2"
LA_IMAGE_SIZE=15032385536
LA_IMAGE_SHA256="d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5"
LA_TG_XTASK_SIZE=280919472
LA_TG_XTASK_SHA256="bbb78e8c453224c2966714f2bfbc412da9dd814d7121da7b539cb75b1cca0140"

ASSET_ROOT="${OFFICIAL_ASSET_ROOT:-$DEFAULT_ASSET_ROOT}"
SOURCE_DIR="$ASSET_ROOT/source"
DOWNLOAD_DIR="$ASSET_ROOT/downloads/original"
IMAGE_DIR="$ASSET_ROOT/work/images"
MANIFEST_DIR="$ASSET_ROOT/manifests"
DECOMPRESS=false

usage() {
    cat <<'EOF'
Usage: verify-official-assets.sh [--decompress]

Verifies the pinned final-2026 source and the two current-share archive byte
sets. With --decompress, creates missing raw images only after
size, SHA256, EXT4, and prebuilt tg-xtask checks pass. Existing raw images are
verified in place and never overwritten.

This verifies known bytes. The separate current-share-attested.txt records
how those bytes were obtained and matched to the current public share.

Environment:
  OFFICIAL_ASSET_ROOT  Asset root on cslab.
EOF
}

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

file_size() {
    wc -c < "$1" | tr -d '[:space:]'
}

verify_source() {
    test -d "$SOURCE_DIR/.git" || fail "official source clone missing: $SOURCE_DIR"

    local head tree
    head="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
    tree="$(git -C "$SOURCE_DIR" rev-parse 'HEAD^{tree}')"
    test "$head" = "$OFFICIAL_HEAD" ||
        fail "official source HEAD is $head, expected $OFFICIAL_HEAD"
    test "$tree" = "$OFFICIAL_TREE" ||
        fail "official source tree is $tree, expected $OFFICIAL_TREE"
    test -z "$(git -C "$SOURCE_DIR" status --porcelain)" ||
        fail "official source clone is not clean"

    for relative_path in \
        cagent-test/agent_lite.c \
        cagent-test/simple_llm_server.c
    do
        test -f "$SOURCE_DIR/$relative_path" ||
            fail "official source file missing: $relative_path"
    done

    verify_sha256 "$SOURCE_DIR/scripts/cagent_testcode.sh" \
        4be062a417119d9a2bc630e8eec782998aed37978644d4302a982641db117074
    verify_sha256 "$SOURCE_DIR/scripts/buildstorm_testcode.sh" \
        2f656a668076803fb465409374b6bcbb1fcbbc4f5c17a72b8ea4695668b9b33e
    verify_sha256 "$SOURCE_DIR/judge/judge_cagent-glibc.py" \
        86b7460b2b24aa8b50cbaefb39e8cd1f677b6e9e5fcc7ed798151c191e35a74c
    verify_sha256 "$SOURCE_DIR/judge/judge_buildstorm-glibc.py" \
        f9bc3c5c640217947775759b5b02aa4ceedfa76728d25d4f06d94ef5bc9d64dd
    verify_sha256 "$SOURCE_DIR/Makefile.sub" \
        3d4f417b0b498d43362fc9db45fcc60c16c915e5703773a82159ea1011369631
    verify_sha256 "$SOURCE_DIR/third_party/iproute2-6.1.0.tar.xz" \
        5ce12a0fec6b212725ef218735941b2dab76244db7e72646a76021b0537b43ab
    verify_sha256 "$SOURCE_DIR/third_party/iproute2/ssfilter.tab.c" \
        9760461fe73f52d0639923447d3b0aaf3cb6356d9ce89b51e7265533355b33fc
}

verify_sha256() {
    local path="$1"
    local expected="$2"
    local actual

    test -f "$path" || fail "file missing: $path"
    actual="$(sha256sum "$path" | cut -d ' ' -f 1)"
    test "$actual" = "$expected" ||
        fail "SHA256 mismatch for $path: $actual, expected $expected"
    printf '%s  %s\n' "$actual" "$path"
}

verify_download() {
    local filename="$1"
    local expected_size="$2"
    local expected_sha256="$3"
    local archive="$DOWNLOAD_DIR/$filename"
    local actual_size

    test -f "$archive" || fail "official download missing: $archive"
    actual_size="$(file_size "$archive")"
    test "$actual_size" = "$expected_size" ||
        fail "$filename is $actual_size bytes, expected $expected_size"
    gzip -t "$archive"
    verify_sha256 "$archive" "$expected_sha256"
}

decompress_image() {
    local filename="$1"
    local expected_size="$2"
    local expected_sha256="$3"
    local arch="$4"
    local expected_tg_size="$5"
    local expected_tg_sha256="$6"
    local archive="$DOWNLOAD_DIR/$filename"
    local image="$IMAGE_DIR/${filename%.gz}"
    local partial="$image.partial"
    local verify_path="$image"
    local actual_size actual_sha

    install -d -m 0755 "$IMAGE_DIR"
    if test -e "$partial"; then
        fail "partial image already exists; inspect it before retrying: $partial"
    fi
    if ! test -e "$image"; then
        gzip -cd "$archive" > "$partial"
        verify_path="$partial"
    fi

    actual_size="$(file_size "$verify_path")"
    test "$actual_size" = "$expected_size" ||
        fail "$(basename "$verify_path") is $actual_size bytes, expected $expected_size"
    actual_sha="$(sha256sum "$verify_path" | cut -d ' ' -f 1)"
    test "$actual_sha" = "$expected_sha256" ||
        fail "SHA256 mismatch for $verify_path: $actual_sha, expected $expected_sha256"
    e2fsck -fn "$verify_path"
    verify_tg_xtask \
        "$arch" "$verify_path" "$expected_tg_size" "$expected_tg_sha256"

    if test "$verify_path" = "$partial"; then
        chmod a-w "$archive" "$partial"
        mv "$partial" "$image"
    fi

    printf '%s  %s\n' "$actual_sha" "$image"
    file "$image"
}

verify_tg_xtask() {
    local arch="$1"
    local image="$2"
    local expected_size="$3"
    local expected_sha256="$4"
    local extracted="$MANIFEST_DIR/.tg-xtask-$arch.partial"
    local actual_size actual_sha

    test ! -e "$extracted" ||
        fail "temporary tg-xtask extraction already exists: $extracted"
    debugfs -R \
        "dump -p /work/tgoskits/target/debug/tg-xtask $extracted" \
        "$image" >/dev/null 2>&1 ||
        fail "prebuilt tg-xtask missing from $image"

    actual_size="$(file_size "$extracted")"
    actual_sha="$(sha256sum "$extracted" | cut -d ' ' -f 1)"
    if test "$actual_size" != "$expected_size" ||
        test "$actual_sha" != "$expected_sha256"; then
        rm -f "$extracted"
        fail "prebuilt tg-xtask mismatch for $arch: size=$actual_size sha256=$actual_sha"
    fi

    printf '%s  %s:%s\n' \
        "$actual_sha" "$image" /work/tgoskits/target/debug/tg-xtask
    file "$extracted"
    rm -f "$extracted"
}

case "${1:-}" in
    "")
        ;;
    --decompress)
        DECOMPRESS=true
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

install -d -m 0755 "$MANIFEST_DIR"

manifest="$MANIFEST_DIR/known-assets-verified.txt"
manifest_partial="$manifest.partial"
test ! -e "$manifest_partial" ||
    fail "partial manifest already exists; inspect it before retrying: $manifest_partial"

{
    printf 'verified_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'source_url=%s\n' \
        'https://github.com/oscomp/testsuits-for-oskernel/tree/final-2026'
    printf 'source_head=%s\n' "$OFFICIAL_HEAD"
    printf 'source_tree=%s\n' "$OFFICIAL_TREE"
    printf 'download_url=%s\n' \
        'https://pan.baidu.com/s/1zTb2NPCp9HE_l_M-3-oczg?pwd=kyva'
    printf 'download_folder=%s\n' '2026OSImage-Pub'
    printf 'verification_scope=%s\n' 'pinned-source-and-current-share-known-bytes'
    verify_source
    verify_download sdcard-rv-pub.img.gz "$RV_ARCHIVE_SIZE" "$RV_ARCHIVE_SHA256"
    verify_download sdcard-la-pub.img.gz "$LA_ARCHIVE_SIZE" "$LA_ARCHIVE_SHA256"
    if "$DECOMPRESS"; then
        decompress_image \
            sdcard-rv-pub.img.gz "$RV_IMAGE_SIZE" "$RV_IMAGE_SHA256" \
            rv "$RV_TG_XTASK_SIZE" "$RV_TG_XTASK_SHA256"
        decompress_image \
            sdcard-la-pub.img.gz "$LA_IMAGE_SIZE" "$LA_IMAGE_SHA256" \
            la "$LA_TG_XTASK_SIZE" "$LA_TG_XTASK_SHA256"
    fi
} | tee "$manifest_partial"

mv "$manifest_partial" "$manifest"

echo "PASS: pinned source and known asset bytes verified"
echo "OPEN: provenance classification requires current-share-attested.txt"
