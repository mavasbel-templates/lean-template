import LeanTemplate.SecretsPort

/-! Inbound adapter: the `secret check NAME` command line. It talks to the core only through
    `SecretsPort` and maps every error to the shared exit codes. -/

namespace LeanTemplate

/-- Usage line printed on a command-line error. -/
def usage : String := "usage: lean_template secret check NAME"

/-- Run the CLI with `args`; `wire` builds the port (composition) only when a command needs it.
    Prints `NAME=<masked>` on success; errors go to stderr without any value. -/
def runCli (wire : IO (Except SecretError SecretsPort)) (args : List String) : IO UInt32 := do
  match args with
  | ["secret", "check", name] =>
    let result ← match ← wire with
      | .error e => pure (.error e)
      | .ok port => port.get name
    match result with
    | .ok secret =>
      IO.println s!"{name}={secret}"
      return 0
    | .error e =>
      IO.eprintln s!"error: {e.message}"
      return e.exitCode
  | _ =>
    IO.eprintln usage
    return 2

end LeanTemplate
