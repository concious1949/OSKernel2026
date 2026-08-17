#!/usr/bin/env bash
# 2026-08-17: bisect which round-2 change broke feature-off byte-identity.
# VALID comparisons only (root `make -B all` flow with the repo's
# .cargo/config.toml + vendor/):
#   pre-session tree -> 2a26af52… (151645Z build)
#   current tree     -> c67b9cae… (round-2-clean build)
# Earlier bisect runs used `make -C kernel build` WITHOUT the repo cargo
# configs -> deps resolved from the container registry cache -> binaries
# NOT comparable (discarded; kept under 2026OSImage-Pub/.local/builds/bisect-*).
# This run uses `make -B kernel-rv` at the repo root (identical flow to
# `make -B all` for the RV target):
#   R0 = current tree (control; must equal c67b9cae…)
#   R3 = current tree minus the executor.rs doc comment + cfg_attr
# Usage: OUT_DIR=/abs/path ./bisect-featureoff.sh
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
OUT_DIR="${OUT_DIR:?set OUT_DIR to a new directory}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
test ! -e "$OUT_DIR"; mkdir -p "$OUT_DIR"

V=$(mktemp -d /tmp/bisect-variant-XXXX)
trap 'rm -rf "$V"' EXIT

extract_base() {
  rm -rf "$V"
  mkdir -p "$V"
  cd "$WORKDIR" && tar cf - --exclude=./2026OSImage-Pub --exclude=./review_packets \
    --exclude=./docs --exclude=./harness --exclude=./tests --exclude=./logs \
    --exclude=./*.img --exclude=./kernel/target . | (cd "$V" && tar xf -)
}

build_variant() {
  local variant="$1"
  extract_base
  if [ "$variant" = R3 ]; then
    python3 - "$V" << 'PYEOF'
import sys, os
V = sys.argv[1]
p = os.path.join(V, "kernel/crates/executor/src/executor.rs")
s = open(p).read()
start = s.index("/// `track_caller` (execslotdiag feature only)")
end = s.index("#[inline]\npub fn current_task()", start)
open(p, "w").write(s[:start] + s[end:])
print("patched R3")
PYEOF
  elif [ "$variant" != R0 ]; then
    echo "unknown variant $variant" >&2; exit 3
  fi
  echo "=== variant $variant: RV feature-off build (root flow) ==="
  docker run --rm --network=none \
    -v "$V:/src:ro" \
    -v "$OUT_DIR:/out" \
    "$CONTEST_IMAGE" \
    bash -c '
mkdir -p /tmp/build && cd /src && tar cf - --exclude=./kernel/target . | (cd /tmp/build && tar xf -) && cd /tmp/build &&
make -B kernel-rv > /out/bisect-$1.log 2>&1 &&
cp kernel-rv /out/$1-kernel-rv &&
sha256sum /out/$1-kernel-rv | tee /out/$1.sha256' sh "$variant"
}

for variant in R0 R3; do
  build_variant "$variant"
done
echo "=== done ==="
cat "$OUT_DIR"/*.sha256
