#!/usr/bin/env bash
# UC-LEAN-N1: bad rev / drift fixtures must be rejected with no publish side effect.
# UC-LEAN-SECRETS-01 / UC-LEAN-SECRETS-N1: the built `lean_template` exe against
# Test/fixtures/ (fake values only) returns the contract exit codes and never prints a value.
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

# Secrets CLI fixtures (subprocess smoke of the real composition root).
cd "$ROOT"
lake build lean_template >/dev/null
BIN="$ROOT/.lake/build/bin/lean_template"
FX="Test/fixtures"
FAKE="example-token-not-real"
out_dir="$(mktemp -d)"

# expect_secret ID WANT_EXIT NAME BACKEND FILE [ALLOWED]
expect_secret() {
  local id="$1" want="$2" name="$3" backend="$4" file="$5" allowed="${6:-}" got=0
  SECRETS_BACKEND="$backend" SECRETS_FILE="$file" SECRETS_ALLOWED_PATHS="$allowed" \
    "$BIN" secret check "$name" >"$out_dir/out" 2>"$out_dir/err" || got=$?
  if [ "$got" -ne "$want" ]; then
    echo "NEGATIVE FAILURE: $id exit $got, expected $want" >&2; fail=1; return
  fi
  if grep -q "$FAKE" "$out_dir/out" "$out_dir/err"; then
    echo "NEGATIVE FAILURE: $id printed the full secret value" >&2; fail=1; return
  fi
  echo "secrets fixture $id: exit $got as expected"
}

expect_secret UC-LEAN-SECRETS-01-envfile 0 API_TOKEN envfile "$FX/good.env"
grep -qx 'API_TOKEN=exam\*\*\*\*' "$out_dir/out" || { echo "NEGATIVE FAILURE: masked output missing" >&2; fail=1; }
expect_secret UC-LEAN-SECRETS-01-vault 0 'secret/app#api_token' vault-shape "$FX/vault.json" secret/app
expect_secret UC-LEAN-SECRETS-N1-malformed 2 GOOD_KEY envfile "$FX/malformed.env"
expect_secret UC-LEAN-SECRETS-N1-missing-file 3 API_TOKEN envfile "$FX/absent.env"
expect_secret UC-LEAN-SECRETS-N1-missing-key 3 NOPE envfile "$FX/good.env"
expect_secret UC-LEAN-SECRETS-N1-bad-json 2 'secret/app#api_token' vault-shape "$FX/vault-malformed.json" secret/app
expect_secret UC-LEAN-SECRETS-N1-bad-backend 2 API_TOKEN other "$FX/good.env"
expect_secret UC-LEAN-SECRETS-N1-denied 4 'secret/admin#root_token' vault-shape "$FX/vault.json" secret/app
if [ "$(grep -cx 'audit event=secret-denied path=secret/admin' "$out_dir/err")" != "1" ]; then
  echo "NEGATIVE FAILURE: denied lookup did not write exactly one audit line" >&2; fail=1
fi
if grep -q 'example-admin-not-real' "$out_dir/out" "$out_dir/err"; then
  echo "NEGATIVE FAILURE: denied lookup printed the value" >&2; fail=1
fi
rm -rf "$out_dir"

if [ "$fail" -eq 0 ]; then echo "negatives check: ok"; fi
exit "$fail"
