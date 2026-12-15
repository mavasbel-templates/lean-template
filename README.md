# Lean Template

Gated Lean 4 starter: `lean-toolchain` + `lakefile.toml` pinned dependency rev +
`lake-manifest.json` lock, built around a tiny pure library and a thin secrets
port with a `secret check` command line.

## Quickstart

```sh
lake update
lake build      # library + lean_template executable
lake test       # all tiers (see Tests)
lake lint
```

Toolchain: `leanprover/lean4:v4.36.0` (must match `lake --version` Lean).
Dependency: `batteries` pinned at rev `v4.36.0` (exact commit locked in
`lake-manifest.json`).

## Run

```sh
cp .env.example .env   # fill in values locally; .env is gitignored
SECRETS_BACKEND=envfile SECRETS_FILE=Test/fixtures/good.env \
  .lake/build/bin/lean_template secret check API_TOKEN
# API_TOKEN=exam****
SECRETS_BACKEND=vault-shape SECRETS_FILE=Test/fixtures/vault.json SECRETS_ALLOWED_PATHS=secret/app \
  .lake/build/bin/lean_template secret check 'secret/app#api_token'
```

Only the masked value is printed (first 4 characters + `****` when longer than 8,
else `****`). Exit codes: `0` success; `2` bad input (malformed secrets file or
JSON, bad name, bad configuration, usage); `3` missing file or secret; `4` denied
vault path, with one stderr line `audit event=secret-denied path=<path>`.

| Variable | Meaning |
|---|---|
| `SECRETS_BACKEND` | `envfile` or `vault-shape` |
| `SECRETS_FILE` | `KEY=VALUE` file, or JSON file shaped like KV-v2 read responses keyed by path |
| `SECRETS_ALLOWED_PATHS` | comma list of readable vault paths (`vault-shape` only) |

## Architecture

| Layer | Path | Role |
|---|---|---|
| core | `LeanTemplate/Basic.lean` | greeting value and its proofs |
| core | `LeanTemplate/SecretsCore.lean` | `SecretError` + exit codes, `Secret`, `mask`, `parseEnv`, `splitName`; theorems `mask_length_le`, `mask_suffix_of_long`, `mask_ne_of_long` |
| port | `LeanTemplate/SecretsPort.lean` | `SecretsPort` (`get : String → IO (Except SecretError Secret)`) |
| adapter | `LeanTemplate/EnvFileSecrets.lean` | `envFileSecrets` over a `KEY=VALUE` file |
| adapter | `LeanTemplate/VaultShapeSecrets.lean` | `vaultShapeSecrets` over a KV-v2-shaped JSON file (`Lean.Data.Json`, allow-list, audit line) |
| inbound adapter | `LeanTemplate/Cli.lean` | `runCli`: `secret check NAME`, errors → exit codes |
| composition | `LeanTemplate/Composition.lean` | `wireSecrets`, `appMain`; the only module that reads the environment |
| executable | `Main.lean` | `lean_template` entry, calls `appMain` |

`lakefile.toml`, `lean-toolchain` and `lake-manifest.json` pin the build.

### Non-goals

No i18n (`LocalePort`) and no persistence (`StorePort`): the template has no
user-facing runtime strings and no persistence use case in the pinned toolchain.

## Tests

`lake test` runs `Test/Basic.lean`: proofs are checked at elaboration and each
runtime check prints its scenario ID (`UC-LEAN-01`, `UC-LEAN-N1`,
`UC-LEAN-SECRETS-01`, `UC-LEAN-SECRETS-N1`) and tier:

- unit: pure core (`parseEnv`, `mask`, `splitName`, exit codes);
- component: `runCli` with a fake `SecretsPort`;
- live: real adapters on `Test/fixtures/` (fake values only);
- e2e: `wireSecrets` + `runCli` in process; the subprocess smoke is in
  `scripts/check_negatives.sh`.

Mutation testing is exempt and coverage is not applicable for this template
(approved plan); the property scripts and `lake test` carry the negatives.

## Gates

```sh
lake build && lake test && lake lint
bash scripts/check_toolchain.sh   # toolchain == lake rev; batteries rev pinned
bash scripts/check_imports.sh     # every LeanTemplate module reachable from root
bash scripts/check_negatives.sh   # N1 fixtures + secrets CLI exit codes, no value printed
bash scripts/check_secrets.sh     # zero findings required
! grep -rn sorry LeanTemplate Test
```

`lake lint` runs Batteries' linter through `lintDriver = "batteries/runLinter"`.
`lake exe mk_all` is a mathlib-only tool and is not available to a
Batteries-based project, so import consistency is enforced by
`scripts/check_imports.sh` instead.
