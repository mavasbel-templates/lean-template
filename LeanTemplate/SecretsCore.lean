/-! `core` (domain) for secrets: pure values, parsing and masking.
    No I/O, no environment, no clock. -/

namespace LeanTemplate

/-- Secrets errors. Messages carry names, paths or line numbers only, never a value. -/
inductive SecretError where
  /-- A secrets-file line is not `KEY=VALUE` (1-based line number). -/
  | malformedLine (line : Nat)
  /-- A vault-shape file is not valid JSON or not shaped like a KV-v2 read response. -/
  | malformedDocument (path : String)
  /-- A secret name does not follow the backend grammar. -/
  | badName (name : String)
  /-- The composition configuration is invalid (variable name only). -/
  | badConfig (name : String)
  /-- The secrets file does not exist or cannot be read. -/
  | missingFile (path : String)
  /-- The secret name has no value in the backend. -/
  | missingSecret (name : String)
  /-- The vault path is not in the allow-list (audited). -/
  | denied (path : String)
  deriving Repr, DecidableEq

/-- Exit code of an error (shared contract: 2 bad input, 3 missing, 4 compliance). -/
def SecretError.exitCode : SecretError → UInt32
  | .malformedLine _ | .malformedDocument _ | .badName _ | .badConfig _ => 2
  | .missingFile _ | .missingSecret _ => 3
  | .denied _ => 4

/-- One-line message of an error; it never contains a secret value. -/
def SecretError.message : SecretError → String
  | .malformedLine n => s!"malformed secrets file at line {n}"
  | .malformedDocument p => s!"malformed vault-shape document: {p}"
  | .badName n => s!"invalid secret name: {n}"
  | .badConfig v => s!"invalid or missing configuration: {v}"
  | .missingFile p => s!"secrets file not found: {p}"
  | .missingSecret n => s!"secret not found: {n}"
  | .denied p => s!"secret path denied: {p}"

/-- Masked form of a value: first 4 characters + `****` when longer than 8, else `****`. -/
def mask (s : String) : String :=
  if 8 < s.length then String.ofList (s.toList.take 4 ++ "****".toList) else "****"

/-- A secret value that masks itself in `toString` and `repr`; only `reveal` returns it. -/
structure Secret where
  /-- The raw value. Call only where the value is needed, never for output. -/
  reveal : String

instance : ToString Secret := ⟨fun s => mask s.reveal⟩

instance : Repr Secret := ⟨fun s _ => Std.Format.text (mask s.reveal)⟩

/-- Drop leading and trailing whitespace from a character list. -/
def trimChars (cs : List Char) : List Char :=
  ((cs.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

/-- A secrets-file key: `[A-Za-z_][A-Za-z0-9_]*`. -/
def isEnvKey : List Char → Bool
  | [] => false
  | c :: cs => (c.isAlpha || c == '_') && cs.all (fun d => d.isAlphanum || d == '_')

/-- Value of a `KEY=VALUE` right-hand side: unquoted, `"..."` or `'...'`; no interpolation. -/
def parseValue (cs : List Char) : Option String :=
  match cs with
  | q :: rest =>
    if q == '"' || q == '\'' then
      match rest.reverse with
      | q' :: inner => if q' == q then some (String.ofList inner.reverse) else none
      | [] => none
    else some (String.ofList cs)
  | [] => some ""

/-- Parse one line: `none` = blank or comment, `some (.ok kv)` = entry, `some (.error ())` = malformed. -/
def parseLine (line : String) : Option (Except Unit (String × String)) :=
  let t := trimChars line.toList
  if t.isEmpty || t.head? == some '#' then none
  else
    let body := if t.take 7 == "export ".toList then trimChars (t.drop 7) else t
    let key := trimChars (body.takeWhile (· != '='))
    let rhs := body.dropWhile (· != '=')
    match rhs, parseValue (trimChars (rhs.drop 1)) with
    | '=' :: _, some v => if isEnvKey key then some (.ok (String.ofList key, v)) else some (.error ())
    | _, _ => some (.error ())

/-- Parse a secrets-file text into `(key, value)` pairs in file order. -/
def parseEnv (text : String) : Except SecretError (List (String × String)) :=
  go 1 (text.splitOn "\n") []
where
  /-- Fold over lines, carrying the 1-based line number and the reversed result. -/
  go : Nat → List String → List (String × String) → Except SecretError (List (String × String))
    | _, [], acc => .ok acc.reverse
    | n, l :: ls, acc =>
      match parseLine l with
      | none => go (n + 1) ls acc
      | some (.ok kv) => go (n + 1) ls (kv :: acc)
      | some (.error ()) => .error (.malformedLine n)

/-- Last value bound to `key` (a later line overrides an earlier one). -/
def lookupEnv (entries : List (String × String)) (key : String) : Except SecretError Secret :=
  match (entries.reverse.find? (·.1 == key)) with
  | some (_, v) => .ok ⟨v⟩
  | none => .error (.missingSecret key)

/-- Split a vault-shape name `<path>#<key>`; both parts non-empty, exactly one `#`. -/
def splitName (name : String) : Except SecretError (String × String) :=
  match name.splitOn "#" with
  | [p, k] => if p.isEmpty || k.isEmpty then .error (.badName name) else .ok (p, k)
  | _ => .error (.badName name)

/-- Split a comma list, trimming entries and dropping empty ones. -/
def splitList (s : String) : List String :=
  (s.splitOn ",").filterMap fun e =>
    let t := String.ofList (trimChars e.toList)
    if t.isEmpty then none else some t

/-- A masked value is at most 8 characters long. -/
theorem mask_length_le (s : String) : (mask s).length ≤ 8 := by
  unfold mask
  split
  · rw [String.length_ofList, List.length_append, List.length_take, String.length_toList]
    simp
    omega
  · decide

/-- For a value longer than 8 characters, the masked form ends with `****`. -/
theorem mask_suffix_of_long (s : String) (h : 8 < s.length) :
    "****".toList <:+ (mask s).toList := by
  simp only [mask, h, ite_true, String.toList_ofList]
  exact List.suffix_append _ _

/-- For a value longer than 8 characters, the masked form never equals the value. -/
theorem mask_ne_of_long (s : String) (h : 8 < s.length) : mask s ≠ s := by
  intro heq
  have := mask_length_le s
  rw [heq] at this
  omega

end LeanTemplate
