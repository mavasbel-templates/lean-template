import LeanTemplate.Composition

/-- `lean_template` executable: delegates to the composition root. -/
def main (args : List String) : IO UInt32 :=
  LeanTemplate.appMain args
