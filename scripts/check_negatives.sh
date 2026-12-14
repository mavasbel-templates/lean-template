#!/usr/bin/env bash
# UC-LEAN-N1: bad rev / drift fixtures must be rejected with no publish side effect.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0

stage_fixture() {
  local dest="$1" tamper="$2"
  mkdir -p "$dest/scripts"
  cp "$ROOT/lean-toolchain" "$ROOT/lakefile.toml" "$dest/"
  cp "$ROOT/scripts/check_toolchain.sh" "$dest/scripts/"
  if [ -f "$ROOT/lake-manifest.json" ]; then
    cp "$ROOT/lake-manifest.json" "$dest/"
  fi
  if [ "$tamper" = "bad-toolchain" ]; then
    echo "leanprover/lean4:v0.0.0-bad" > "$dest/lean-toolchain"
  fi
  if [ "$tamper" = "no-manifest" ]; then
    rm -f "$dest/lake-manifest.json"
  fi
}

# Fixture 1: tampered toolchain rev must be rejected.
tmp1="$(mktemp -d)"
stage_fixture "$tmp1" bad-toolchain
if bash "$tmp1/scripts/check_toolchain.sh" >/dev/null 2>&1; then
  echo "NEGATIVE FAILURE: tampered toolchain accepted" >&2
  fail=1
else
  echo "negative fixture 1 (bad rev): rejected as expected"
fi
rm -rf "$tmp1"

# Fixture 2: missing manifest must be rejected.
tmp2="$(mktemp -d)"
stage_fixture "$tmp2" no-manifest
if bash "$tmp2/scripts/check_toolchain.sh" >/dev/null 2>&1; then
  echo "NEGATIVE FAILURE: missing manifest accepted" >&2
  fail=1
else
  echo "negative fixture 2 (missing manifest): rejected as expected"
fi
rm -rf "$tmp2"

if [ "$fail" -eq 0 ]; then echo "negatives check: ok"; fi
exit "$fail"
