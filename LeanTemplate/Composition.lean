import LeanTemplate.Cli
import LeanTemplate.EnvFileSecrets
import LeanTemplate.VaultShapeSecrets

/-! `composition`: the only module that reads the environment. It wires the secrets adapter
    chosen by `SECRETS_BACKEND` into the CLI. -/

namespace LeanTemplate

/-- Build the secrets adapter from an environment lookup function. -/
def wireSecrets (env : String → IO (Option String)) : IO (Except SecretError SecretsPort) := do
  let some file ← env "SECRETS_FILE" | return .error (.badConfig "SECRETS_FILE")
  if file.isEmpty then return .error (.badConfig "SECRETS_FILE")
  match ← env "SECRETS_BACKEND" with
  | some "envfile" => return .ok (envFileSecrets file)
  | some "vault-shape" =>
    let allowed := splitList ((← env "SECRETS_ALLOWED_PATHS").getD "")
    return .ok (vaultShapeSecrets file allowed)
  | _ => return .error (.badConfig "SECRETS_BACKEND")

/-- Process entry point: real environment, real adapters. -/
def appMain (args : List String) : IO UInt32 :=
  runCli (wireSecrets fun n => IO.getEnv n) args

end LeanTemplate
