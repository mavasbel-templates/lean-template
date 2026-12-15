import Lean.Data.Json
import LeanTemplate.SecretsPort

/-! `adapters`: `VaultShapeSecrets` reads a JSON file shaped like KV-v2 read responses,
    keyed by path. No network, no SDK. -/

namespace LeanTemplate

open Lean (Json)

/-- Member `k` of a JSON object: `none` when absent, `malformedDocument` when `j` is no object. -/
def objMember (file : String) (j : Json) (k : String) : Except SecretError (Option Json) :=
  match j with
  | .obj _ => .ok (j.getObjVal? k).toOption
  | _ => .error (.malformedDocument file)

/-- Look `<path>#<key>` up in a parsed vault-shape document. -/
def vaultLookup (file : String) (doc : Json) (path key : String) : Except SecretError Secret := do
  let name := s!"{path}#{key}"
  let some entry ← objMember file doc path | .error (.missingSecret name)
  let some outer ← objMember file entry "data" | .error (.malformedDocument file)
  let some data ← objMember file outer "data" | .error (.malformedDocument file)
  match ← objMember file data key with
  | some (.str v) => .ok ⟨v⟩
  | some _ => .error (.malformedDocument file)
  | none => .error (.missingSecret name)

/-- Secrets adapter over a vault-shape JSON file; paths outside `allowed` are denied and audited
    with one stderr line `audit event=secret-denied path=<path>`. -/
def vaultShapeSecrets (file : System.FilePath) (allowed : List String) : SecretsPort where
  get name := do
    match splitName name with
    | .error e => return .error e
    | .ok (path, key) =>
      if !allowed.contains path then
        IO.eprintln s!"audit event=secret-denied path={path}"
        return .error (.denied path)
      match ← (IO.FS.readFile file).toBaseIO with
      | .error _ => return .error (.missingFile file.toString)
      | .ok text =>
        match Json.parse text with
        | .error _ => return .error (.malformedDocument file.toString)
        | .ok doc => return vaultLookup file.toString doc path key

end LeanTemplate
