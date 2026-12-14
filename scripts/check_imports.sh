#!/usr/bin/env bash
# Import-consistency gate (replaces mathlib's `lake exe mk_all --check`):
# every module under LeanTemplate/ must be reachable from the root module,
# and the root must not be empty. Exit 0 = consistent, 1 = orphan module.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
fail=0
for file in $(find LeanTemplate -name '*.lean' | LC_ALL=C sort); do
  mod="${file%.lean}"; mod="${mod//\//.}"
  if ! grep -qx "import $mod" LeanTemplate.lean LeanTemplate/*.lean 2>/dev/null; then
    if [ "$mod" != "LeanTemplate" ]; then
      echo "ORPHAN MODULE: $mod is not imported by any root module" >&2
      fail=1
    fi
  fi
done
if ! grep -q '^import ' LeanTemplate.lean; then
  echo "ROOT MODULE: LeanTemplate.lean imports nothing" >&2
  fail=1
fi
if [ "$fail" -eq 0 ]; then echo "imports check: ok"; fi
exit "$fail"
