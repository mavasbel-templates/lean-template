/-! `lean-lib` core: pure greeting value with machine-checked properties. -/

/-- Canonical greeting produced by the template. -/
def hello : String := "Hello, template!"

/-- The greeting is exactly the documented placeholder. -/
theorem hello_eq : hello = "Hello, template!" := rfl

/-- The greeting is non-empty (checked by compiled evaluation). -/
theorem hello_nonempty : hello ≠ "" := by native_decide

/-- The greeting has the documented length (checked by compiled evaluation). -/
theorem hello_length : hello.length = 16 := by native_decide
