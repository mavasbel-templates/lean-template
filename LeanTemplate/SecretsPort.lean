import LeanTemplate.SecretsCore

/-! `ports`: the abstract secrets interface. Adapters build a value of this structure. -/

namespace LeanTemplate

/-- Outbound port: look a secret up by name. -/
structure SecretsPort where
  /-- Return the secret bound to `name`, or the error that explains why not. -/
  get : String → IO (Except SecretError Secret)

end LeanTemplate
