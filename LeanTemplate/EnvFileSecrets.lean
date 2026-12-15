import LeanTemplate.SecretsPort

/-! `adapters`: `EnvFileSecrets` reads a `KEY=VALUE` secrets file on every lookup. -/

namespace LeanTemplate

/-- Secrets adapter over a `KEY=VALUE` file at `path`; the name is the key. -/
def envFileSecrets (path : System.FilePath) : SecretsPort where
  get name := do
    match ← (IO.FS.readFile path).toBaseIO with
    | .error _ => return .error (.missingFile path.toString)
    | .ok text => return parseEnv text >>= (lookupEnv · name)

end LeanTemplate
