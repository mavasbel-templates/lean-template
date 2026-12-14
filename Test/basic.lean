import LeanTemplate.Basic

-- UC-LEAN-01: the checked-in greeting is exactly the documented placeholder.
example : hello = "Hello, template!" := hello_eq

-- UC-LEAN-01: the greeting has the documented length.
example : hello.length = 16 := hello_length

-- UC-LEAN-N1: malformed input is rejected at type level (empty ≠ greeting).
example : hello ≠ "" := hello_nonempty

/-- `lake test` driver: the examples above are checked at elaboration time. -/
def main : IO UInt32 := do
  IO.println "lean-template tests: ok"
  return 0
