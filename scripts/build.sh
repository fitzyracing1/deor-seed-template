#!/usr/bin/env bash
# Build one signed deor seed per regular file in payload/ (offline).
#
#   scripts/build.sh <signing-key.pem> [payload-dir] [out-dir]
#
# Several files: ONE SEED PER FILE. payload/a.txt -> dist/a.txt.seed.py.
# Files in subfolders are included; payload/docs/a.txt -> dist/docs__a.txt.seed.py
# (path separators become "__"). Two inputs that would map to the same seed name
# are an error. To ship a whole folder as one seed, zip it and put the zip in payload/.
#
# The key is passed as a FILE PATH only. Key material is never accepted as an
# argument, never printed and never written anywhere by this script.
# deor itself must be available: set DEOR_HOME to a clone of
# https://github.com/fitzyracing1/deor, or install it so `python3 -m deor` works.
# Optional: DEOR_SIGNER_FP=ed25519:<16 hex> pins the expected signer during verify.
set -euo pipefail
umask 077

usage() {
  echo "usage: $0 <signing-key.pem> [payload-dir] [out-dir]" >&2
  exit 2
}

if [ $# -lt 1 ] || [ $# -gt 3 ]; then usage; fi
KEY=$1
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PAYLOAD_DIR=${2:-$ROOT/payload}
OUT_DIR=${3:-$ROOT/dist}

case "$KEY" in
  *"BEGIN"*"PRIVATE KEY"*)
    echo "error: pass the PATH to the key file, not the key itself." >&2
    exit 2 ;;
esac
if [ ! -f "$KEY" ] || [ ! -r "$KEY" ]; then
  echo "error: key file not found or not readable: $KEY" >&2
  exit 1
fi
if [ ! -d "$PAYLOAD_DIR" ]; then
  echo "error: payload directory not found: $PAYLOAD_DIR" >&2
  exit 1
fi

# Locate deor (builder + trusted verifier).
if [ -n "${DEOR_HOME:-}" ]; then
  export PYTHONPATH="$DEOR_HOME/src${PYTHONPATH:+:$PYTHONPATH}"
fi
if ! python3 -c "import deor" 2>/dev/null; then
  echo "error: deor not found. Clone https://github.com/fitzyracing1/deor and set DEOR_HOME to it." >&2
  exit 1
fi
if ! python3 -c "import cryptography" 2>/dev/null; then
  echo "error: the 'cryptography' package is required to build: pip install cryptography" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

# Collect regular files in payload/ recursively (sorted). Symlinks are not followed.
files=()
while IFS= read -r -d '' f; do
  files+=("$f")
done < <(find "$PAYLOAD_DIR" -type f ! -name .gitkeep -print0 | LC_ALL=C sort -z)
if [ ${#files[@]} -eq 0 ]; then
  echo "error: no files in $PAYLOAD_DIR" >&2
  exit 1
fi

declare -A seen=()
names=()
for f in "${files[@]}"; do
  rel=${f#"$PAYLOAD_DIR"/}
  name=${rel//\//__}.seed.py
  if [ -n "${seen[$name]:-}" ]; then
    echo "error: '$rel' and '${seen[$name]}' both map to seed name '$name'" >&2
    exit 1
  fi
  seen[$name]=$rel
  names+=("$name")
done

trust_args=()
if [ -n "${DEOR_SIGNER_FP:-}" ]; then
  trust_args=(--trust "$DEOR_SIGNER_FP")
  echo "pinning trusted signer $DEOR_SIGNER_FP"
fi

rm -f -- "$OUT_DIR"/*.seed.py "$OUT_DIR/SHA256SUMS.txt"
for i in "${!files[@]}"; do
  f=${files[$i]}
  seed="$OUT_DIR/${names[$i]}"
  python3 -m deor build "$f" --key "$KEY" -o "$seed"
  # Trusted, independent verifier (not the seed's own decoder).
  python3 -m deor verify "$seed" "${trust_args[@]}"
done

( cd "$OUT_DIR" && sha256sum -- *.seed.py > SHA256SUMS.txt && cat SHA256SUMS.txt )
echo "built and verified ${#files[@]} seed(s) in $OUT_DIR"
