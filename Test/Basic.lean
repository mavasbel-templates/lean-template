import LeanTemplate

open LeanTemplate

-- UC-LEAN-01: the checked-in greeting is exactly the documented placeholder.
example : hello = "Hello, template!" := hello_eq

-- UC-LEAN-01: the greeting has the documented length.
example : hello.length = 16 := hello_length

-- UC-LEAN-N1: malformed input is rejected at type level (empty ≠ greeting).
example : hello ≠ "" := hello_nonempty

-- UC-LEAN-SECRETS-01 (unit, proof): a masked long value ends with `****` and differs from it.
example : "****".toList <:+ (mask "example-token-not-real").toList :=
  mask_suffix_of_long _ (by decide)
example : mask "example-token-not-real" ≠ "example-token-not-real" :=
  mask_ne_of_long _ (by decide)

/-- Structural equality of results, for test assertions only. -/
instance {ε α : Type} [BEq ε] [BEq α] : BEq (Except ε α) where
  beq
    | .ok a, .ok b => a == b
    | .error a, .error b => a == b
    | _, _ => false

/-- Fake value used by every fixture; never a real secret. -/
def fake : String := "example-token-not-real"

/-- Record one named check; returns `true` when it passed. -/
def check (name : String) (ok : Bool) : IO Bool := do
  IO.println s!"{if ok then "pass" else "FAIL"} {name}"
  return ok

/-- Exit code of an error result, `0` for success. -/
def codeOf : Except SecretError Secret → UInt32
  | .ok _ => 0
  | .error e => e.exitCode

/-- Does `hay` contain `needle`? -/
def has (hay needle : String) : Bool := (hay.splitOn needle).length > 1

/-- Unit tier: pure core. -/
def unitTests : IO (List Bool) := do
  let env := "# c\n\nexport A=\"x y\"\nB='q'\nC = plain\nC=last\n"
  let parsed := parseEnv env
  return [
    ← check "UC-LEAN-SECRETS-01 unit mask long" (mask fake == "exam****"),
    ← check "UC-LEAN-SECRETS-01 unit mask short" (mask "12345678" == "****"),
    ← check "UC-LEAN-SECRETS-01 unit secret toString/repr mask"
      (toString (Secret.mk fake) == "exam****" && reprStr (Secret.mk fake) == "exam****"),
    ← check "UC-LEAN-SECRETS-01 unit parseEnv"
      (parsed == .ok [("A", "x y"), ("B", "q"), ("C", "plain"), ("C", "last")]),
    ← check "UC-LEAN-SECRETS-01 unit later key wins"
      ((parsed >>= (lookupEnv · "C")).toOption.map (·.reveal) == some "last"),
    ← check "UC-LEAN-SECRETS-01 unit splitName" (splitName "kv/app#k" == .ok ("kv/app", "k")),
    ← check "UC-LEAN-SECRETS-01 unit splitList" (splitList " a, ,b " == ["a", "b"]),
    ← check "UC-LEAN-SECRETS-N1 unit malformed line -> 2"
      (parseEnv "A=1\nnot a pair\n" == .error (.malformedLine 2)
        && (SecretError.malformedLine 2).exitCode == 2),
    ← check "UC-LEAN-SECRETS-N1 unit unterminated quote -> 2"
      (parseEnv "A=\"open\n" == .error (.malformedLine 1)),
    ← check "UC-LEAN-SECRETS-N1 unit bad key -> 2" (parseEnv "1A=x" == .error (.malformedLine 1)),
    ← check "UC-LEAN-SECRETS-N1 unit missing key -> 3"
      (codeOf (parsed >>= (lookupEnv · "Z")) == 3),
    ← check "UC-LEAN-SECRETS-N1 unit bad name -> 2"
      (splitName "nohash" == .error (.badName "nohash") && splitName "a#" == .error (.badName "a#")
        && (SecretError.badName "x").exitCode == 2),
    ← check "UC-LEAN-SECRETS-N1 unit codes 3/4"
      ((SecretError.missingFile "f").exitCode == 3 && (SecretError.denied "p").exitCode == 4),
    ← check "UC-LEAN-SECRETS-N1 unit messages carry no value"
      (!has (SecretError.malformedLine 2).message fake)
  ]

/-- A fake port backed by a fixed table (component tier). -/
def fakePort (table : List (String × String)) : SecretsPort where
  get name := pure (lookupEnv table name)

/-- Run the CLI with captured output (stdout and stderr together). -/
def runCaptured (wire : IO (Except SecretError SecretsPort)) (args : List String) :
    IO (String × UInt32) :=
  IO.FS.withIsolatedStreams (runCli wire args)

/-- Component tier: the CLI through a fake port. -/
def componentTests : IO (List Bool) := do
  let wire := pure (.ok (fakePort [("API_TOKEN", fake)]))
  let (out, code) ← runCaptured wire ["secret", "check", "API_TOKEN"]
  let (out3, code3) ← runCaptured wire ["secret", "check", "NOPE"]
  let (_, code2) ← runCaptured wire ["secret"]
  let (_, codeCfg) ← runCaptured (pure (.error (.badConfig "SECRETS_BACKEND")))
    ["secret", "check", "API_TOKEN"]
  return [
    ← check "UC-LEAN-SECRETS-01 component masked output"
      (code == 0 && has out "API_TOKEN=exam****" && !has out fake),
    ← check "UC-LEAN-SECRETS-N1 component missing -> 3" (code3 == 3 && has out3 "NOPE"),
    ← check "UC-LEAN-SECRETS-N1 component usage -> 2" (code2 == 2),
    ← check "UC-LEAN-SECRETS-N1 component bad config -> 2" (codeCfg == 2)
  ]

/-- Live tier: real adapters on the file system fixtures under `Test/fixtures/`. -/
def liveTests : IO (List Bool) := do
  let envF := envFileSecrets "Test/fixtures/good.env"
  let ok ← envF.get "API_TOKEN"
  let short ← envF.get "SHORT_TOKEN"
  let vault := vaultShapeSecrets "Test/fixtures/vault.json" ["secret/app"]
  let vok ← vault.get "secret/app#api_token"
  let (audit, denied) ← IO.FS.withIsolatedStreams (vault.get "secret/admin#root_token")
  return [
    ← check "UC-LEAN-SECRETS-01 live envfile"
      (ok.toOption.map (·.reveal) == some fake && short.toOption.map (·.reveal) == some "tiny"),
    ← check "UC-LEAN-SECRETS-01 live vault-shape" (vok.toOption.map (·.reveal) == some fake),
    ← check "UC-LEAN-SECRETS-N1 live envfile malformed -> 2"
      (codeOf (← (envFileSecrets "Test/fixtures/malformed.env").get "GOOD_KEY") == 2),
    ← check "UC-LEAN-SECRETS-N1 live envfile missing file -> 3"
      (codeOf (← (envFileSecrets "Test/fixtures/absent.env").get "API_TOKEN") == 3),
    ← check "UC-LEAN-SECRETS-N1 live envfile missing key -> 3" (codeOf (← envF.get "NOPE") == 3),
    ← check "UC-LEAN-SECRETS-N1 live vault denied -> 4 + one audit line"
      (codeOf denied == 4 && audit == "audit event=secret-denied path=secret/admin\n"),
    ← check "UC-LEAN-SECRETS-N1 live vault missing path/key -> 3"
      (codeOf (← (vaultShapeSecrets "Test/fixtures/vault.json" ["secret/none"]).get "secret/none#k")
          == 3
        && codeOf (← vault.get "secret/app#nope") == 3),
    ← check "UC-LEAN-SECRETS-N1 live vault malformed JSON -> 2"
      (codeOf (← (vaultShapeSecrets "Test/fixtures/vault-malformed.json" ["secret/app"]).get
        "secret/app#api_token") == 2),
    ← check "UC-LEAN-SECRETS-N1 live vault wrong shape -> 2"
      (codeOf (← (vaultShapeSecrets "Test/fixtures/vault-shape-wrong.json" ["secret/app"]).get
        "secret/app#api_token") == 2),
    ← check "UC-LEAN-SECRETS-N1 live vault missing file -> 3"
      (codeOf (← (vaultShapeSecrets "Test/fixtures/absent.json" ["secret/app"]).get
        "secret/app#api_token") == 3)
  ]

/-- Environment lookup over a fixed table (stands in for the process environment). -/
def envOf (table : List (String × String)) (n : String) : IO (Option String) :=
  pure (table.lookup n)

/-- e2e tier (in process): the real composition wiring with real adapters. -/
def e2eTests : IO (List Bool) := do
  let envCfg := envOf [("SECRETS_BACKEND", "envfile"), ("SECRETS_FILE", "Test/fixtures/good.env")]
  let vaultCfg := envOf [("SECRETS_BACKEND", "vault-shape"),
    ("SECRETS_FILE", "Test/fixtures/vault.json"), ("SECRETS_ALLOWED_PATHS", "secret/app")]
  let (out, code) ← runCaptured (wireSecrets envCfg) ["secret", "check", "API_TOKEN"]
  let (outV, codeV) ← runCaptured (wireSecrets vaultCfg) ["secret", "check", "secret/app#api_token"]
  let (outD, codeD) ← runCaptured (wireSecrets vaultCfg) ["secret", "check", "secret/admin#root_token"]
  let (_, codeB) ← runCaptured (wireSecrets (envOf [("SECRETS_BACKEND", "other"),
    ("SECRETS_FILE", "x")])) ["secret", "check", "A"]
  let (_, codeF) ← runCaptured (wireSecrets (envOf [("SECRETS_BACKEND", "envfile")]))
    ["secret", "check", "A"]
  return [
    ← check "UC-LEAN-SECRETS-01 e2e envfile" (code == 0 && has out "exam****" && !has out fake),
    ← check "UC-LEAN-SECRETS-01 e2e vault-shape" (codeV == 0 && !has outV fake),
    ← check "UC-LEAN-SECRETS-N1 e2e denied -> 4 + audit"
      (codeD == 4 && has outD "audit event=secret-denied path=secret/admin"
        && !has outD "example-admin-not-real"),
    ← check "UC-LEAN-SECRETS-N1 e2e unknown backend -> 2" (codeB == 2),
    ← check "UC-LEAN-SECRETS-N1 e2e missing SECRETS_FILE -> 2" (codeF == 2)
  ]

/-- `lake test` driver: proofs above are checked at elaboration; runtime checks below. -/
def main : IO UInt32 := do
  let results := (← unitTests) ++ (← componentTests) ++ (← liveTests) ++ (← e2eTests)
  let failed := results.countP (!·)
  if failed == 0 then
    IO.println s!"lean-template tests: ok ({results.length} checks)"
    return 0
  IO.eprintln s!"lean-template tests: {failed} of {results.length} failed"
  return 1
