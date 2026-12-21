# Lean Template

Gated Lean 4 starter built around a small pure core library and a thin secrets
port with a `secret check` command line. It is a Lean/Lake template: the
toolchain, dependency revision and manifest are pinned, the core proofs are
machine-checked, and the runtime behaviour is exercised by unit, component,
live and e2e checks.

## Overview

What this template gives you:

- a pure core (`LeanTemplate.Basic`, `LeanTemplate.SecretsCore`) with Lean
  theorems checked at elaboration;
- one outbound port (`SecretsPort`) and two file-backed adapters:
  `envFileSecrets` for `KEY=VALUE` files and `vaultShapeSecrets` for a JSON
  file shaped like KV-v2 read responses, with an allow-list and an audit line;
- one inbound adapter (`LeanTemplate.Cli`) exposing `secret check NAME`;
- a composition root (`LeanTemplate.Composition`) that is the only module
  reading process environment variables;
- a pinned build (`lean-toolchain`, `lakefile.toml`, `lake-manifest.json`), a
  test executable (`lake test`), a linter (`lake lint`) and shell gates under
  `scripts/`.

The template prints only masked secret values. It is not a general-purpose
application framework: there is no HTTP API, database/persistence layer or
internationalisation layer in the template (see [Non-goals](#non-goals)).

## Architecture

![Class: LeanTemplate modules, ports and theorems](docs/design/2026-12-20-23-44-lean-template-guide.drawio.svg)

Layers and modules:

| Layer | Path | Role |
|---|---|---|
| core | `LeanTemplate/Basic.lean` | `hello` value and theorems `hello_eq`, `hello_nonempty`, `hello_length` |
| core | `LeanTemplate/SecretsCore.lean` | `SecretError` (7 cases) with `exitCode`/`message`, `Secret` with masked `ToString`/`Repr`, `mask`, `parseEnv`, `lookupEnv`, `splitName`, `splitList`; theorems `mask_length_le`, `mask_suffix_of_long`, `mask_ne_of_long` |
| port | `LeanTemplate/SecretsPort.lean` | `SecretsPort` (`get : String → IO (Except SecretError Secret)`) |
| adapter | `LeanTemplate/EnvFileSecrets.lean` | `envFileSecrets` over a `KEY=VALUE` file |
| adapter | `LeanTemplate/VaultShapeSecrets.lean` | `vaultShapeSecrets`, `vaultLookup`, `objMember` over a KV-v2-shaped JSON file with allow-list and audit line |
| inbound adapter | `LeanTemplate/Cli.lean` | `runCli`: `secret check NAME`, usage, exit-code mapping |
| composition | `LeanTemplate/Composition.lean` | `wireSecrets`, `appMain`; builds the adapter from `SECRETS_*` environment variables |
| executable | `Main.lean` | `lean_template` entry; calls `appMain` |
| root library | `LeanTemplate.lean` | imports every `LeanTemplate` module |

The dependency direction points inward: `SecretsPort` imports
`SecretsCore`; both adapters and `Cli` depend on the port abstraction; core
modules perform no I/O, read no environment and use no clock.
`LeanTemplate.Composition` is the only module that reads the process
environment (`IO.getEnv`) and constructs concrete adapters.

`lakefile.toml`, `lean-toolchain` and `lake-manifest.json` pin the build:
`leanprover/lean4:v4.37.1`, `batteries` at `v4.37.0` (locked commit
`18769424d1fbdc9c879be31a1c59d2f3aa5622b1`).

### Non-goals

No i18n (`LocalePort`) and no persistence (`StorePort`): the template has no
user-facing runtime strings and no persistence use case in the pinned
toolchain.

## Command flow

![Sequence: secret check](docs/design/2026-12-20-23-44-lean-template-guide-sequence-secret-check.drawio.svg)

For `lean_template secret check NAME`:

1. `Main.main` delegates to `appMain` in the composition root.
2. `wireSecrets` reads `SECRETS_FILE` and `SECRETS_BACKEND` from the process
   environment and constructs `envFileSecrets` or `vaultShapeSecrets`. Missing
   or invalid configuration returns `SecretError.badConfig`.
3. `runCli` calls `SecretsPort.get NAME`. The envfile adapter reads and parses
   the file, then looks up the key. The vault-shape adapter splits
   `<path>#<key>`, checks the allow-list (printing one audit line on denial),
   parses the JSON and walks `path → data → data → key`.
4. On success `runCli` prints `NAME=<masked>` to stdout and exits `0`. Masking
   keeps the first four characters plus `****` when the value is longer than
   8 characters, otherwise it prints `****`; `Secret` also masks itself in
   `toString` and `repr`.
5. On error `runCli` prints one `error: <message>` line to stderr and exits
   with the shared code (`2` bad input/configuration/usage, `3` missing
   file or secret, `4` denied vault path). Error messages never contain a
   secret value.

### Exit codes

| Exit | Meaning |
|---|---|
| `0` | secret found and printed masked |
| `2` | bad input: malformed secrets file or JSON, bad secret name, bad/missing configuration, usage error |
| `3` | missing file or missing secret |
| `4` | vault path denied by the allow-list; stderr carries one line `audit event=secret-denied path=<path>` |

## Quickstart and instructions

Prerequisites: `elan` (which selects and installs the toolchain named in
`lean-toolchain`), Lake (bundled with Lean 4), `bash` and `python3` (used by
`scripts/check_toolchain.sh`). The first build fetches the pinned `batteries`
dependency and places build output under `.lake/` (gitignored). Network access
is needed for that first dependency fetch.

Toolchain and dependency:

- `lean-toolchain` contains `leanprover/lean4:v4.37.1`.
- `lake --version` must report Lean version `4.37.1` (it also reports the Lake
  version); `scripts/check_toolchain.sh` fails on mismatch.
- `lakefile.toml` requires `batteries` at input revision `v4.37.0`;
  `lake-manifest.json` locks the exact commit. Do not edit the manifest by
  hand. Run `lake update` only when intentionally changing the dependency pin,
  then re-run all gates.

Build, test and lint from the repository root:

```sh
lake build      # library + lean_template executable
lake test       # all tiers; expected: lean-template tests: ok (33 checks)
lake lint       # expected: -- Linting passed for LeanTemplate.
```

Environment configuration:

Copy `.env.example` to `.env` for your own reference if you want a local
placeholder file (`.env` is gitignored), or export the variables directly. The
binary reads the process environment; it does not load `.env` automatically.
`.env.example` contains placeholder names only.

| Variable | Meaning |
|---|---|
| `SECRETS_BACKEND` | `envfile` or `vault-shape` |
| `SECRETS_FILE` | `KEY=VALUE` file, or JSON file shaped like KV-v2 read responses keyed by path |
| `SECRETS_ALLOWED_PATHS` | comma-separated list of readable vault paths (`vault-shape` only) |

Run examples with the checked-in fake fixtures:

```sh
SECRETS_BACKEND=envfile SECRETS_FILE=Test/fixtures/good.env \
  .lake/build/bin/lean_template secret check API_TOKEN
# API_TOKEN=exam****

SECRETS_BACKEND=envfile SECRETS_FILE=Test/fixtures/good.env \
  .lake/build/bin/lean_template secret check SHORT_TOKEN
# SHORT_TOKEN=****

SECRETS_BACKEND=vault-shape SECRETS_FILE=Test/fixtures/vault.json \
  SECRETS_ALLOWED_PATHS=secret/app \
  .lake/build/bin/lean_template secret check 'secret/app#api_token'
# secret/app#api_token=exam****
```

Negative examples:

```sh
SECRETS_BACKEND=other SECRETS_FILE=Test/fixtures/good.env \
  .lake/build/bin/lean_template secret check API_TOKEN
# stderr: error: invalid or missing configuration: SECRETS_BACKEND ; exit 2

.lake/build/bin/lean_template secret
# stderr: usage: lean_template secret check NAME ; exit 2

SECRETS_BACKEND=vault-shape SECRETS_FILE=Test/fixtures/vault.json \
  SECRETS_ALLOWED_PATHS=secret/app \
  .lake/build/bin/lean_template secret check 'secret/admin#root_token'
# stderr: audit event=secret-denied path=secret/admin
#         error: secret path denied: secret/admin ; exit 4
```

## Tests and gates

`lake test` builds and runs `Test/Basic.lean`. Theorems and proof examples
are checked at elaboration; runtime checks print their scenario ID and tier.
Expected result: 33 `pass` lines ending with
`lean-template tests: ok (33 checks)`.

Test tiers:

- unit: pure core (`parseEnv`, `mask`, `splitName`, `splitList`, `lookupEnv`,
  exit codes and error messages);
- component: `runCli` with a fake `SecretsPort`;
- live: real adapters against `Test/fixtures/` (fake values only);
- e2e: `wireSecrets` plus `runCli` in process; the subprocess smoke of the
  real executable is in `scripts/check_negatives.sh`.

One command per gate, all run from the repository root:

| Gate | Command | Expected result |
|---|---|---|
| build | `lake build` | exit `0`, `Build completed successfully` |
| test | `lake test` | exit `0`, `lean-template tests: ok (33 checks)` |
| lint | `lake lint` | exit `0`, `-- Linting passed for LeanTemplate.` |
| toolchain | `bash scripts/check_toolchain.sh` | exit `0`, `toolchain check: ok (leanprover/lean4:v4.37.1)` |
| imports | `bash scripts/check_imports.sh` | exit `0`, `imports check: ok` |
| negatives | `bash scripts/check_negatives.sh` | exit `0`, `negatives check: ok` |
| secrets | `bash scripts/check_secrets.sh` | exit `0`, `secrets check: ok` |
| no `sorry` | `! grep -rn sorry LeanTemplate Test` | exit `0` with no output |

`lake lint` runs Batteries' linter through
`lintDriver = "batteries/runLinter"`. `lake exe mk_all` is a mathlib-only tool
and is not available to a Batteries-based project, so import consistency is
enforced by `scripts/check_imports.sh` instead.

`scripts/check_toolchain.sh` also fails on a missing manifest or a
`batteries` input revision other than `v4.37.0`. `scripts/check_negatives.sh`
runs the tampered-toolchain and missing-manifest fixtures plus the built CLI
against every fixture, requiring the documented exit codes, exact masked
output and no printed secret value.

Mutation testing is exempt and coverage is not applicable for this template
(approved plan); the property scripts and `lake test` carry the negatives.

CI (`.github/workflows/ci.yml`) runs on `ubuntu-26.04` with
`leanprover/lean-action@v1.7.1` and runs the same build, test, lint, script
and `sorry` commands on every push and pull request.

## Extension recipe

Example: add another secrets adapter or a new core operation while keeping
the hexagonal boundary.

1. **Core first (pure).** Add the pure value, parser or theorem to
   `LeanTemplate/SecretsCore.lean` (or a new `LeanTemplate/<Name>Core.lean`).
   Keep it free of I/O and environment reads; add theorem statements and
   proofs beside the definitions.
2. **Port.** Extend `LeanTemplate/SecretsPort.lean` or add a new port module
   whose fields use only core types. Adapters return a value of the port
   structure; callers depend on the port, not the adapter.
3. **Adapter.** Add `LeanTemplate/<Name>Secrets.lean` implementing
   `SecretsPort` (for example a new backend that returns `SecretsPort` from a
   constructor function). Keep I/O and file parsing in this adapter and map
   failures to `SecretError`.
4. **Composition.** Wire the new adapter in
   `LeanTemplate/Composition.lean` inside `wireSecrets`, reading any new
   variables only there. Document new variables in `.env.example` and the
   configuration table above.
5. **Inbound command.** Add the new command branch in
   `LeanTemplate/Cli.lean` inside `runCli`, or keep the existing
   `secret check NAME` shape if the change is adapter-only.
6. **Root import.** If you added a module under `LeanTemplate/`, import it in
   `LeanTemplate.lean` (and from the module that uses it). Otherwise
   `scripts/check_imports.sh` reports `ORPHAN MODULE` and fails.
7. **Tests and fixtures.** Add unit, component, live and e2e checks in
   `Test/Basic.lean` with scenario IDs and the matching tier. Put fixture
   values under `Test/fixtures/` using fake values only. If the CLI contract
   or exit codes change, extend `scripts/check_negatives.sh` and update the
   exit-code table and sequence diagram.
8. **Verify.** Run `lake build && lake test && lake lint`, then
   `bash scripts/check_toolchain.sh`, `bash scripts/check_imports.sh`,
   `bash scripts/check_negatives.sh`, `bash scripts/check_secrets.sh` and
   `! grep -rn sorry LeanTemplate Test`; re-export any changed diagram and
   re-run the gates.

To add a new theorem about masking or parsing, prove it in
`LeanTemplate/SecretsCore.lean` or `LeanTemplate/Basic.lean` and reference it
from `Test/Basic.lean`; do not add `sorry` to make a gate pass.

## Use recommendations

Use this template when you want a small, proof-checked Lean 4 CLI/library
with one clear outbound port and file-backed secret adapters, or as a starting
point for a Lean component whose boundary you want to keep explicit.

Do not use it for an HTTP API, database persistence or i18n application
without adding the corresponding ports, adapters and use cases first; those
are intentionally outside the template.

Rules of thumb:

- Keep `SecretsCore` and `Basic` pure: no `IO`, file reads or environment
  lookups. Read the environment only in `LeanTemplate.Composition`.
- Depend on `SecretsPort` in `Cli` and any new inbound code; construct
  concrete adapters only in composition.
- Never print or log `Secret.reveal`. Use the masked `toString`/`repr` or
  `mask` for every output path, and keep error messages free of values.
- Keep the vault allow-list explicit. Denials must write exactly one
  `audit event=secret-denied path=<path>` line to stderr and exit `4`.
- Treat `lean-toolchain`, `lakefile.toml` and `lake-manifest.json` as locked
  build inputs. Update them together when upgrading Lean or Batteries, then
  re-run the whole gate.
- Commit only fake fixture values; real secrets stay in gitignored `.env`
  files or the process environment.
- Work in the order: implement core and port, add adapter and wiring, add
  tests, then run build, test, lint, scripts and the `sorry` check. If you add
  a module, remember the root import before running gates.

Security notes: the envfile adapter reads the file on every lookup and does
not interpolate variables; the vault-shape adapter reads a local JSON file
with no network or SDK call. File paths and secret names appear in error
messages, but values do not. Masked output reveals up to the first four
characters of values longer than eight characters, so treat even masked
output as sensitive in logs and screenshots.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `TOOLCHAIN MISMATCH: lean-toolchain=... lake-lean=...` | installed Lean/Lake from `lake --version` does not match `lean-toolchain` | run `lake --version`; let `elan` install/use `leanprover/lean4:v4.37.1`; re-run `bash scripts/check_toolchain.sh` |
| `MISSING lake-manifest.json (run lake update)` | manifest missing after cleaning or bad checkout | restore `lake-manifest.json` or run `lake update`, keep `batteries` input revision `v4.37.0`, then re-run `bash scripts/check_toolchain.sh` |
| `UNPINNED batteries rev in lake-manifest.json` | manifest `batteries` entry is missing or `inputRev` is not `v4.37.0` | restore the pinned manifest or update the dependency intentionally and verify the lock commit; re-run the toolchain gate |
| `ORPHAN MODULE: LeanTemplate.<Name> is not imported by any root module` | a module under `LeanTemplate/` is not imported by `LeanTemplate.lean` or another imported module | add `import LeanTemplate.<Name>` to `LeanTemplate.lean` (or the parent module) and re-run `bash scripts/check_imports.sh` |
| `lake lint` fails or `grep -rn sorry` finds a match | linter warning or unfinished proof | remove `sorry` and fix the proof/lint finding; re-run `lake build && lake test && lake lint` |
| CLI exits `2` with `invalid or missing configuration: SECRETS_BACKEND` or `SECRETS_FILE` | backend or file variable is unset, empty or not `envfile`/`vault-shape` | export a supported `SECRETS_BACKEND` and a non-empty `SECRETS_FILE`; check `.env` is not assumed to be auto-loaded |
| CLI exits `2` with `malformed secrets file at line N` or `malformed vault-shape document` | envfile line is not `KEY=VALUE` (including bad key or unterminated quote), or JSON is invalid/not KV-v2 shaped | fix the reported line or the nested `path → data → data → key` string shape; no value is printed |
| CLI exits `2` with `invalid or missing configuration` even though variables are set | variable was set only in a file and not exported to the process | export the variables in the process that runs the binary |
| CLI exits `3` with `secrets file not found` or `secret not found` | file path is wrong relative to the working directory, or key/path does not exist | run from the repository root or pass an existing path; check the key name in the envfile fixture or `<path>#<key>` in the vault fixture |
| CLI exits `4` with `secret path denied` and an audit line | vault path is not listed in `SECRETS_ALLOWED_PATHS` | add the path to the comma-separated allow-list; expect exactly one audit line on stderr and no value |
| `lake test` fails on live checks | fixtures missing or command not run from the repository root | run `lake test` from the repository root; verify `Test/fixtures/` contains the fake fixtures |
| `lake exe mk_all` is unavailable | `mk_all` is a mathlib tool, not available in a Batteries-based template | use `bash scripts/check_imports.sh` for import consistency |
| CI is red while local gates are green | a command or fixture was changed locally but not committed, or CI runs the full gate list | run every command in [Tests and gates](#tests-and-gates) locally, commit fixtures/source changes, and check the workflow log on `ubuntu-26.04` |

## License

Apache License 2.0. See [LICENSE](LICENSE) for the full terms.

## Diagrams

| File | Kind | Title | Parent | Embed |
|---|---|---|---|---|
| `docs/design/2026-12-20-23-44-lean-template-guide.drawio` | Class | Class: LeanTemplate modules, ports and theorems | `README.md` | Architecture |
| `docs/design/2026-12-20-23-44-lean-template-guide-sequence-secret-check.drawio` | Sequence | Sequence: secret check | `README.md` | Command flow |

Each source has a committed `.drawio.svg` export embedded above.
