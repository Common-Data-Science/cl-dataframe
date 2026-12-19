# ABCL.md — ABCL support: status, root cause, and spike findings (Epic D)

Working notes for **Epic D** (ABCL support) — **LANDED (`dcac864`)**. The
design questions live in `ROADMAP.md` (D1–D3, now resolved); this file records
the *empirical* findings from the construction spike and the fix that was
implemented (the four `defstruct`s → `defclass`).

**Environment:** ABCL 1.9.2 (MacPorts), Java 21.0.13.1, OpenJDK 64-Bit
Server VM. (ABCL prints a harmless
`Failed to introspect virtual threading methods: java.lang.reflect.InaccessibleObjectException`
warning at startup on this Java; it does not affect results.)

## Current status

| Impl | Suite | Notes |
|------|-------|-------|
| SBCL | 200/200 green | primary |
| ECL  | 200/200 green | |
| CCL  | 200/200 green | |
| ABCL | 200/200 green | **fixed by Epic D** (`dcac864`): `defstruct` → `defclass` |

Before the fix, ABCL was **41/101** — 60 tests ERRORED, not 60 bugs but one
construction failure reproduced at every site that builds a struct. The
`defclass` conversion resolves it; the suite is now green on all four.

## Root cause (confirmed by spike)

ABCL's `defstruct` creates a **`STRUCTURE-CLASS`** whose direct superclass is
**`STRUCTURE-OBJECT`**, not `STANDARD-OBJECT`:

```
BAZ: metaclass=STRUCTURE-CLASS CPL=(BAZ STRUCTURE-OBJECT T)
FOO: metaclass=STANDARD-CLASS  CPL=(FOO STANDARD-OBJECT T)
```

ABCL 1.9.2's `make-instance` generic function has **no working method for
structure classes**. The method table is:

```
qualifiers=NIL  specializers=(SYMBOL)                       lambda-list=(CLASS &REST INITARGS)
qualifiers=NIL  specializers=(FUNCALLABLE-STANDARD-CLASS)   lambda-list=(CLASS &REST INITARGS)
qualifiers=NIL  specializers=(STANDARD-CLASS)               lambda-list=(CLASS &REST INITARGS)
qualifiers=(BEFORE) specializers=(CLASS)                    lambda-list=(CLASS &REST INITARGS)
```

`compute-applicable-methods` on `(make-instance 'baz)` *reports* the
`(SYMBOL)` method as applicable, yet the call still signals

```
No primary methods for the generic function #<STANDARD-GENERIC-FUNCTION MAKE-INSTANCE>.
```

(`subtypep` confirms a structure class is **not** a `standard-class`.)

Every `%make-*` helper in `src/` (pre-Epic F) built instances with the no-arg
`(make-instance 'column)` + `setf`-on-`slot-value` pattern; that
`make-instance` call is exactly where all 60 tests died. (The helpers are gone
since Epic F; instances are built with keyword initargs.) The structs themselves
(`defstruct` forms) load fine on ABCL — only instantiation fails.

## What was tested (spike matrix)

| Pattern | ABCL 1.9.2 | SBCL / ECL / CCL |
|---------|-----------|------------------|
| `defstruct` + no-arg `make-instance` + `setf slot-value` (current) | ❌ "No primary methods" | ✅ (current, 200/200) |
| `defstruct` + generated positional constructor (`make-baz`) | ✅ | ✅ |
| `defstruct` + named constructor `(:constructor %mk (x))` | ❌ "Malformed property list" | ✅ |
| `defstruct` + `(:constructor nil)` (current `column`/`data-frame`) | ✅ loads | ✅ (current) |
| `copy-structure` on a structure instance | ✅ | ✅ |
| **`defclass` + no-arg `make-instance` + `setf slot-value`** | ✅ | ✅ |
| short-name `slot-value`/`setf` (`'x`, not `'baz-x`) | ✅ | ✅ |
| `typep` against a `defclass` class | ✅ | ✅ |

The `defclass` row was verified on **all four implementations** with a
standalone spike (no-arg `make-instance`, `setf` on `slot-value`, `:initform`
defaults, `typep`): correct result and `T` on SBCL, ECL, CCL, and ABCL.

## The fix (landed — answers D1)

**Convert the four `defstruct`s (`typed-vector`, `column`, `data-frame`,
`grouping`) to `defclass`** — implemented in `dcac864`. The existing `%make-*`
helpers already use the no-arg `make-instance` + `setf slot-value` pattern, so
they needed no change beyond the type definition itself. This is the
least-invasive pattern:

- one uniform construction path, no `#+` gates;
- it *removes* workarounds: `(:constructor nil)` and the ECL
  "Not a valid function name" collision comment become unnecessary (a
  `defclass` generates no constructor, so the hand-written `make-column` /
  `make-data-frame` cannot collide);
- short-name `slot-value`/`setf` is already portable across all four impls.

### Follow-on edits the conversion required (all done)

1. **`src/types.lisp`** — `tv-data` / `tv-type` called the
   defstruct-*generated* accessors `typed-vector-data` /
   `typed-vector-element-type`. Those disappear under `defclass`; switched to
   `slot-value` forms. These were the **only** generated-accessor uses in
   the codebase — every other accessor is already hand-written.
2. **Print representation** — `column` and `typed-vector` have no
   `print-object` methods, so their default print changes from
   `#S(COLUMN ...)` to `#<COLUMN ...>`. Verified by grep: no test or example
   depends on `#S(`. (`data-frame` and `grouping` already have
   `print-object` methods in `src/print.lisp`.)
3. **`copy-structure`** — not used anywhere (verified by grep); nothing to
   port.

### Verification status (resolved by the implementation)

- The implementation used **plain `defclass` slots** (no `:accessor`/`:initarg`/
  `:initform`), so the unverified-slot-options question was moot at the time —
  the conversion sidestepped it entirely. **Superseded by Epic F**: the four
  classes now use `:reader`/`:accessor`/`:initarg` slot options and keyword
  initargs (verified on all four impls; the `%make-*` helpers are gone).
- The full suite has been run against the converted source: **200/200 on
  SBCL, ECL, CCL and ABCL** (`dcac864`; 200/200 after Epic F).

## Open questions carried from ROADMAP (Epic D) — all resolved

- **D1. Construction strategy.** RESOLVED → `defclass` + no-arg `make-instance`
  + `setf slot-value` (see above); implemented in `dcac864`, green matrix.
- **D2. Scope.** RESOLVED → full 200/200 parity on ABCL (achieved; one
  mechanical change, no subset).
- **D3. `loop`/predicate caveats.** RESOLVED → the spike found no ABCL-specific
  violation beyond `make-instance`; `AGENTS.md` caveats updated for the
  `defclass` conversion.