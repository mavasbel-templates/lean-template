# Lean Template

Gated Lean 4 starter: `lean-toolchain` + `lakefile.toml` pinned dependency rev +
`lake-manifest.json` lock, built around a tiny pure library.

## Quickstart

```sh
lake update
lake build
lake test
lake lint
```

Toolchain: `leanprover/lean4:v4.36.0` (must match `lake --version` Lean).
Dependency: `batteries` pinned at rev `v4.36.0` (exact commit locked in
`lake-manifest.json`).

## Gates

```sh
bash scripts/check_toolchain.sh   # toolchain == lake rev; batteries rev pinned
bash scripts/check_imports.sh     # every LeanTemplate module reachable from root
bash scripts/check_negatives.sh   # N1 fixtures: bad rev / missing manifest rejected
bash scripts/check_secrets.sh     # zero findings required
```

`lake lint` runs Batteries' linter through `lintDriver = "batteries/runLinter"`.
`lake exe mk_all` is a mathlib-only tool and is not available to a
Batteries-based project, so import consistency is enforced by
`scripts/check_imports.sh` instead.

## Layout

- `LeanTemplate/` — `lean-lib` core (pure lemmas, no `Main`)
- `lakefile.toml`, `lean-toolchain`, `lake-manifest.json` — `lean-lake` composition root
- `Test/` — `lake test` driver (`UC-LEAN-01` / `UC-LEAN-N1`)
