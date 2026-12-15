import LeanTemplate.Basic
import LeanTemplate.SecretsCore
import LeanTemplate.SecretsPort
import LeanTemplate.EnvFileSecrets
import LeanTemplate.VaultShapeSecrets
import LeanTemplate.Cli
import LeanTemplate.Composition

/-! `lean-lib` root. Hexagonal layout:
    core `LeanTemplate.Basic`, `LeanTemplate.SecretsCore` (pure);
    port `LeanTemplate.SecretsPort`;
    adapters `LeanTemplate.EnvFileSecrets`, `LeanTemplate.VaultShapeSecrets`, inbound `LeanTemplate.Cli`;
    composition `LeanTemplate.Composition` (the only module that reads the environment). -/
