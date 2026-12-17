# ABCL.md — ABCL support: status, root cause, and spike findings (Epic D)

Working notes for **Epic D** (ABCL support). The design questions live in
`ROADMAP.md` (D1–D3); this file records the *empirical* findings from the
construction spike and the verified fix direction.

**Environment:** ABCL 1.9.2 (MacPorts), Java 21.0.13.1, OpenJDK 64-Bit
Server VM. (ABCL prints a harmless
`Failed to introspect virtual threading methods: java.lang.reflect.InaccessibleObjectException`
warning at startup on this Java; it does not affect results.)

## Current status

| Impl | Suite | Notes |
|------|-------|-------|
| SBCL | 197/197 green | primary |
| ECL  | 197/197 green | |
| CCL  | 197/197 green | |
| ABCL | **41/101** — 60 tests ERRORED | every error has the same root cause |

The 60 errored tests are not 60 bugs: they are one construction failure
reproduced at every site that builds a struct.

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

Every `%make-*` helper in `src/` builds instances with the no-arg
`(make-instance 'column)` + `setf`-on-`slot-value` pattern; that
`make-instance` call is exactly where all 60 tests die. The structs themselves
(`defstruct` forms) load fine on ABCL — only instantiation fails.

## What was tested (spike matrix)

| Pattern | ABCL 1.9.2 | SBCL / ECL / CCL |
|---------|-----------|------------------|
| `defstruct` + no-arg `make-instance` + `setf slot-value` (current) | ❌ "No primary methods" | ✅ (current, 197/197) |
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

## Verified fix direction (answers D1)

**Convert the four `defstruct`s (`typed-vector`, `column`, `data-frame`,
`grouping`) to `defclass`.** The existing `%make-*` helpers already use the
no-arg `make-instance` + `setf slot-value` pattern, so they need no change
beyond the type definition itself. This is the least-invasive pattern:

- one uniform construction path, no `#+` gates;
- it *removes* workarounds: `(:constructor nil)` and the ECL
  "Not a valid function name" collision comment become unnecessary (a
  `defclass` generates no constructor, so the hand-written `make-column` /
  `make-data-frame` cannot collide);
- short-name `slot-value`/`setf` is already portable across all four impls.

### Follow-on edits the conversion requires

1. **`src/types.lisp:141,145`** — `tv-data` / `tv-type` call the
   defstruct-*generated* accessors `typed-vector-data` /
   `typed-vector-element-type`. Those disappear under `defclass`; switch them
   to `slot-value` forms. These are the **only** generated-accessor uses in
   the codebase — every other accessor is already hand-written.
2. **Print representation** — `column` and `typed-vector` have no
   `print-object` methods, so their default print changes from
   `#S(COLUMN ...)` to `#<COLUMN ...>`. Verified by grep: no test or example
   depends on `#S(`. (`data-frame` and `grouping` already have
   `print-object` methods in `src/print.lisp`.)
3. **`copy-structure`** — not used anywhere (verified by grep); nothing to
   port.

### What remains unverified (for the implementation phase)

- `defclass` slot options beyond `:initform` (`:accessor`, `:initarg`,
  `:reader`, `:writer`) on ECL/ABCL — the spike used `:initform` only. The
  ECL caveat in `AGENTS.md` is about *defstruct* slot options, not defclass,
  but ECL should be re-verified before adopting `:accessor`/`:initarg`.
- Full `abcl --load tests/run.lisp` after the conversion (the spike was
  standalone; the real suite has not been run against a converted source).

## Open questions carried from ROADMAP (Epic D)

- **D1. Construction strategy.** → *Spike answer: `defclass` + no-arg
  `make-instance` + `setf slot-value` (see above).* Awaiting implementation
  and a green matrix.
- **D2. Scope.** Full 197/197 parity on ABCL, or a documented subset?
  (The spike suggests full parity is reachable with one mechanical change.)
- **D3. `loop`/predicate caveats.** Audit the portability rules (no `loop`,
  no `while`, hand-written accessors) for anything that is ABCL-specific
  rather than ECL-specific, so the caveats in `AGENTS.md` stay truthful.
  (The spike found no ABCL-specific violation beyond `make-instance`.)