#!/usr/bin/env bash
# UC-LEAN-01 toolchain gate: lean-toolchain matches lake's Lean; manifest rev pinned.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
fail=0

toolchain="$(tr -d ' \t\r\n' < lean-toolchain)"
lake_lean="v$(lake --version | sed -E 's/.*Lean version ([0-9]+\.[0-9]+\.[0-9]+).*/\1/')"
# lake --version prints e.g. "Lake version 5.0.0-... (Lean version 4.37.1)"
if [ "$toolchain" != "leanprover/lean4:$lake_lean" ]; then
  echo "TOOLCHAIN MISMATCH: lean-toolchain=$toolchain lake-lean=leanprover/lean4:$lake_lean" >&2
  fail=1
fi

if [ ! -f lake-manifest.json ]; then
  echo "MISSING lake-manifest.json (run lake update)" >&2
  fail=1
else
  rev="$(python3 -c 'import json,sys
pkgs = json.load(open("lake-manifest.json"))["packages"]
hit = [p for p in pkgs if p.get("name") == "batteries"]
sys.stdout.write((hit[0].get("rev") or "") + " " + (hit[0].get("inputRev") or "") if hit else "")' 2>/dev/null || true)"
  if [ -z "$rev" ] || [ "${rev##* }" != "v4.37.0" ] || [ "${rev%% *}" = "" ]; then
    echo "UNPINNED batteries rev in lake-manifest.json (got '$rev')" >&2
    fail=1
  fi
fi

if [ "$fail" -eq 0 ]; then echo "toolchain check: ok ($toolchain)"; fi
exit "$fail"
