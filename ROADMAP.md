# ROADMAP — open questions and future epics

Working notes. Items here are **not decided**: each "Q" is a real choice left to
the user. A "recommendation" is *only* a suggestion to anchor the discussion, not
an assumption. This file tracks the *design* of future work; the *current build
state* lives in `AGENTS.md` (*Current state* / *Build & test status*).

**Current base (high level, as of the 0.2.0 release):**

- **Epic A is landed through A.5** (committed: `4c209d8` partial + `493e0be`
  `mutate` + `e25d113` `group-by` + `e2df5c7` deterministic `group-by` ordering +
  `ad050ca` positional access). `coerce-name` normalises a symbol-or-string to
  a **string** (Q1/Q4 resolved: `coerce-name`, `symbol-name` coercion) and is
  used in `make-column`, `df-column`, `make-data-frame`, `rename`,
  `df-without-columns`, `add-column`, `mutate` and `group-by`. `df-names`
  returns a **list of strings** (D-REPR decided and enforced by the
  `df/names-is-a-list` test).
- **Epic C is landed** — `aggregate` and its 5 tests are live on SBCL/ECL/CCL/ABCL
  (197/197): string-only name-building, per-column `fun` resolution with
  `:mean` default, `reduce`-based custom functions (SBCL `apply` workaround),
  NA-aware type inference in `make-column`, and the `#+NIL` gates dropped.
- **A.1–A.5 are COMPLETE** — `string-to-symbol` is fully removed from `src/`,
  `cbind`'s paren bug is fixed, `group-by` ordering is deterministic across
  implementations, and core accessors accept a 0-based integer index
  (`df-column` / `df-column-p`, via the new `column-index-out-of-range`
  condition). See A.1–A.5 below.
- **Test status:** SBCL, ECL, CCL and ABCL **197/197, 0 FAILED, 0 ERRORED** —
  green. Since the 152/152 baseline: `17de4d0` (error-report + print-object
  fixes), `c620b43` (`col-set!` NA-model reconciliation), `c057823` (`rbind`
  target validation), `2298f71` (lossless NA export + `:na-mask`
  reconstruction — see M5), each with a regression test. ABCL was **38/84** —
  broken at construction (`make-instance` has no primary methods); **fixed by
  Epic D** (`dcac864`, `defstruct` → `defclass`; see below). The earlier
  `CBIND` / `MUTATE/REPLACE` / `MUTATE/ADD-AND-REPLACE` errors are all
  resolved.
- `tv-length` / `tv-coerce` are now **defined** (`types.lisp`); the earlier
  "exported-but-undefined" note is resolved. `#:aggregate` is **live** (no
  `#+NIL`; Epic C landed — see Epic C above).
- **No rewrite work is in flight.** Epic A (through A.5) and Epic C are both
  landed and committed; the working tree is clean.

---

## DECISIONS (locked — enforced, do not re-litigate)

These are settled choices. Each is backed by a test so a future change is
caught rather than allowed to drift. *Do not* reopen these without an explicit
user request; they are requirements, not open questions.

- **D-SCOPE — the data frame describes data; it does not compute on it.** The
data frame is a *description* of data, not a computation engine. Numeric
conversion/extraction is **Epic E** (below): converting data frames into
numerical arrays, with the placement decision (in this package vs a separate
Lisp package) still open.
- **D-NAMING — strings only; symbols are out.** Column/frame names are
**strings**; the lenient symbol coercion (`coerce-name` accepting symbols) is
a pre-1.0 crutch and should be converted away ("convert hard"). No backwards
compatibility is required until **1.0.0** (we are at **0.2.0**), so breaking
changes are allowed now. This resolves **Q3** (lenient coercion is a migration
crutch, not permanent), **M2** (break, don't coerce — the 1.0.0 line is the
compat boundary), and unblocks **M6** (the `row` → `df-row` rename is now
clear to do).

- **D-REPR — `df-names` returns a LIST.** `df-names` (src/dataframe.lisp:16)
  returns the `names` slot, which `make-data-frame` fills with
  `(mapcar #'coerce-name …)` — a **list of strings**, NOT a vector. A vector
  (`#(…)`) would be more R-like (`names()` is a character vector) but is
  deliberately rejected: `equal` is type-sensitive, so a list-vs-vector
  mismatch silently breaks every `df-names` comparison. Enforced by the
  `df/names-is-a-list` test in tests/dataframe-tests.lisp, which asserts
  `(listp (df-names df))` and `(not (vectorp (df-names df)))`.
  *Decided this session; the 7 `df-names` expectations were moved from vector
  literals `#(…)` to list literals `'(...)` accordingly.*

---

## Epic A — Column names as strings, accessed by string or number (this release)

Motivation: the current model normalizes names to **symbols** via
`string-to-symbol` (column.lisp:52: `intern` + upcase into `CL-DATAFRAME`) and
compares them with `:test #'eq`. This produced the keyword-vs-bare-symbol
mismatch that blocked the `aggregate` work and is a general source of fragility
(package-qualified print names like `CL-DATAFRAME::COL1`, upcasing surprises,
global symbol-table pollution from `intern`). The proposal: **names are
strings**, the API is **lenient** (a symbol is coerced, not an error),
comparisons are **case-sensitive**, and columns are reachable **by name or by
position**.

### A.1 — Name normalisation  ✅ DONE (Q2/Q3 remain open recommendations)
- **Q1. Coercion of a symbol to a string.** RESOLVED → `coerce-name` uses
  `symbol-name` (option (a)); a keyword coerces to its upcase name
  (`:group` → `"GROUP"`).
  - (a) `symbol-name` (preserves the symbol's stored name — keywords/CL symbols
    are **upcase**, so `:group` → `"GROUP"`),
  - (b) lowercase the symbol name (`:group` → `"group"`),
  - (c) reject symbols outright (not "lenient").
  - *Recommendation: (a) `symbol-name` — least surprising for a Common Lisp
    user; the "upcase from a keyword" consequence is noted in Q2.*
- **Q2. Consequence of case-sensitive + keyword coercion.** RESOLVED → moot:
  with D-NAMING landed, symbols no longer coerce at all, so the
  keyword-vs-string divergence cannot arise. Lookups stay true
  case-sensitive (`:test 'equal`), R-like; no case-insensitivity added.
- **Q3. Is lenient coercion permanent or a migration crutch?** RESOLVED → a
  migration crutch: symbols are being converted away (D-NAMING); no backwards
  compatibility is required until 1.0.0.
- **Q4. Name of the new normalizer.** Replace `string-to-symbol`
  (column.lisp:52) with what? `coerce-name`? `as-name`?
  - *Recommendation: `coerce-name`.*

### A.2 — Comparison sites  ✅ DONE
Switch name comparisons from `:test #'eq` to `:test 'equal`, and add
`:test 'equal` to the dedup. Status (verified this session):
- **DONE (committed):** `df-column-p` / `df-column` (dataframe.lisp ~97-98),
  `make-data-frame` dedup (dataframe.lisp ~81), `df-without-columns`
  (verbs.lisp ~82/85), `rename` (verbs.lisp ~40/41), `add-column` producer path,
  **and now `mutate` + `group-by`** (`493e0be`, `e25d113`) — all use `coerce-name`
  + `:test 'equal`. `string-to-symbol` is fully removed from `src/`.
- **REMAINING:**
  - `cbind` paren bug — **RESOLVED** (the `setf` now sits inside the inner
    `let`; the `cbind` test passes, suite 134/134 on SBCL/ECL).
  - `verbs.lisp:397` — `aggregate` key-name normalisation (paused; revisit under
    Epic C, where name-building simplifies to `format nil "~A-~A"`).

### A.3 — Numeric (positional) column access  ✅ DONE
- **Q5. Scope of number access this release.** RESOLVED → core accessors only:
  an integer index is accepted by `df-column` / `df-column-p` (dataframe.lisp),
  so `select`, `group-by`, `add-column`, `row` and `as-list-of-lists` inherit it
  through `df-column`. `drop-columns` / `rename-columns` / `from-list-of-lists`
  are unchanged (wider verb coverage is a possible follow-on).
- **Q6. Index base.** RESOLVED → **0-based** (matching `col-ref` / `row df i` /
  `slice` semantics).
- **Q7. Error semantics.** RESOLVED → distinct `column-index-out-of-range`
  condition (new, exported; mirrors `unknown-column`). `df-column-p` returns
  `NIL` for a negative or out-of-range index; `df-column` signals
  `column-index-out-of-range`.
- **Q8. Is number access a separate epic?** RESOLVED → kept in Epic A for the
  core `df-column` accessors; wider verb coverage can be a follow-on.
- *Implementation: `ad050ca` (committed). New `df/positional-column-access`
  test (8 assertions); suite green on SBCL/ECL/CCL (142/142).*

### A.4 — Printing  ✅ DONE (no code change needed)
- The `symbol-name` calls the A.4 note referenced are already gone: `print.lisp`
  uses `(col-name col)` directly (a string) in the header and `print-object`.
- **Q9. Header format.** Open (recommendation: keep `"NAME (TYPE)"`, no
  upcasing). The current code already matches the recommendation — no change
  required.

### A.5 — Test churn  ✅ DONE
- All `df-names` comparisons in `tests/dataframe-tests.lisp` now compare against
  **string** lists (`'("NAME" "GROUP" "HEIGHT")` etc.) and `find` uses
  `:test 'equal`. The only remaining symbol-list expectation is in the
  `#+NIL`-gated aggregate tests (Epic C territory, not Epic A).
- **Q10. Fixture name casing.** Open (recommendation: (a) keep the keyword
  fixture). The current state already matches the recommendation — the
  `iris-frame` fixture uses `(:name :group :height)` and the expectations use
  upcase strings.

---

## Epic B — Row labels / row access by string  **(PARKED — future epic, confirmed)**

Rows are currently purely positional (integers): `col-ref col i`,
`row df i` (dataframe.lisp:131), `df-copy-column`, and `grouping-groups` =
`(KEY-VECTOR . ROW-INDICES)` (verbs.lisp:298). There is **no** row-name
concept. This is a new feature, not a rename, and is deferred per the user's
decision. Open questions when it is picked up:
- **B1. Storage.** A `row-labels` slot on `data-frame` (a parallel vector), a
  dedicated label column, or a separate label frame?
- **B2. API.** `df-row df "label"`, `slice-by-label`, `rename-rows`? How does
  it compose with the existing integer `row` / `slice` / `df-copy-column`?
- **B3. Grouping.** `grouping-groups` currently keys on integer indices; do
  groups carry their label(s)?
- **B4. Label integrity.** Must labels be unique? May a label be `*na*`/`nil`?
- **B5. Release plan.** This is "not for a few releases" — confirm target
  release/semver before starting.
- *Recommendation for when resumed: a parallel `row-labels` slot with a
  `df-row`/`slice-by-label` accessor, unique-and-non-NA labels, 1-based for
  R-familiarity in labels but 0-based for index access.*

---

## Epic C — `aggregate`  ✅ DONE

`aggregate` and its 5 tests are live (no `#+NIL`). The rewrite was done on
top of the Epic A model, where name-building simplifies to
`(format nil "~A-~A" name token)` — no `intern` / `symbol-name` /
`symbol-package`:

- **C1. Name-building.** RESOLVED → an aggregated column is simply
  `(format nil "~A-~A" (col-name tcol) token)` where `token` is the keyword's
  name (via the new `agg-token` helper) or `"FN"` for an anonymous function.
  The `symbol-package`/`intern` dance is dropped.
- **C2. FUN resolution.** RESOLVED → `resolve-agg-fun` resolves per-column:
  `fun` is a function, an aggregation keyword (`*aggregations*`: `:count :sum
  :mean :min :max`), or a hash table mapping column names → keyword/function;
  a column **absent** from the table falls back to the default `:mean`.
  `functionp` is checked **before** `gethash` so a function stored in the
  table is never (mis)compared against the keyword keys of `*aggregations*`.
- **C3. SBCL type-inference bug.** RESOLVED → root-caused: `(apply #'+ xs 0)`
  trips SBCL's type inference at compile time (`SIMPLE-TYPE-ERROR …
  (VALUES-LIST 0)`). The custom-function test lambda now uses
  `(reduce #'+ xs :initial-value 0.0d0)` instead — same sum, no buggy
  construct.
- **C4. NA-aware numeric inference.** RESOLVED → option (a): `make-column`
  infers its type from the **non-missing** values only (filtering `nil` and
  `*na*` before `infer-type`). Done in `column.lisp`, not `infer-type`, so
  `types.lisp` stays `*na*`-free and `infer-type`'s contract is unchanged.
  Verified by the `aggregate/ignores-na` test plus the existing NA tests.
- **C5. Test typo.** RESOLVED → the lambda now computes the **sum**
  (`(reduce #'+ xs :initial-value 0.0d0)`), matching the comment and expected
  value (`30.0d0`).
- **C6. `#'+`/`#'-`/`#'min`/`#'max` as aggregation functions** and the
  `fun-name` helper were part of the reverted draft; re-derived cleanly: any
  function works via the general `fun` argument (no special-casing), and the
  naming helper is `agg-token` (replacing `fun-name`).
- **C7. Re-enable.** RESOLVED → the `#+NIL` is dropped from `aggregate` and
  from all 5 tests; the suite was green on SBCL/ECL/CCL at the time (152/152;
  197/197 now).

---

## Epic E — data frame → numerical arrays  **(PARKED — future epic)**

Per **D-SCOPE**: the data frame describes data; extracting it into numerical
arrays for computing is Epic E. **Parked by user decision** — do not pick up
until the user un-parks it. The open decision when picked up is **where the
conversion lives**: in `cl-dataframe` itself, or in a separate Lisp package
that depends on it (keeping the core lean and the numeric dependencies
optional). Related open questions when picked up:
- **E1. Placement.** In-package (extra system/component in this asd) vs a
  separate Quicklisp-visible package depending on `cl-dataframe`?
- **E2. Array shapes.** One array per column (the `(vector . na-mask)` export
  already exists — M5), a 2-D array, or both?
- **E3. NA policy in arrays.** Fillers (lossy), a parallel mask, or error on
  NA-containing columns?
- **E4. Dependency policy.** If separate: does it depend on FiveAM/tests, or
  ship minimal?

---

## Epic D — ABCL support  ✅ DONE (landed)

DECIDED: ABCL support is named **Epic D**. **LANDED (`dcac864`):** the four
`defstruct`s (`typed-vector`, `column`, `data-frame`, `grouping`) are now plain
`defclass`es. ABCL's `make-instance` has no method for `STRUCTURE-OBJECT`, so
the old structs could not be instantiated (the suite was **38/84**); with
`defclass` they construct normally and the suite is **197/197** on
SBCL/ECL/CCL/ABCL. This was an implementation-compatibility epic, not a
feature epic. Root cause + spike: `ABCL.md`.

Resolution:
- **D1. Construction strategy.** RESOLVED → `defclass` + no-arg `make-instance`
  + `setf` on `slot-value` (the `%make-*` pattern, unchanged). The spike
  (`ABCL.md`) found ABCL's `make-instance` has no method for `STRUCTURE-OBJECT`;
  `defclass` instances construct normally. Landed in `dcac864`.
  **Updated by the Epic F spike** (F3/F4): the `%make-*` pattern is superseded —
  the four classes now use `:reader`/`:accessor`/`:initarg` slot options and
  keyword initargs (verified on all four impls).
- **D2. Scope.** RESOLVED → full 197/197 parity on ABCL (achieved; one
  mechanical change, no documented subset).
- **D3. `loop`/predicate caveats.** RESOLVED → the spike found no ABCL-specific
  violation beyond `make-instance`; the `AGENTS.md` portability caveats are
  updated for the `defclass` conversion (plain slots, hand-written accessors).
- **Spike status (done).** Findings + verified fix direction in **`ABCL.md`**;
  the conversion is landed and the matrix is green on all four impls.

---

## Epic F — CLOS verbs: generic functions over classes  **(landed)**

Motivation: the verbs (`select`, `filter`, `mutate`, …) are plain `defun`s
that dispatch on a `data-frame` by argument position. Making them **generic
functions** specialized on the frame *class* would let users extend the verb
set for their own `data-frame` subclasses (open classes + open methods) — the
CL-native expression of R's S3/S4 dispatch — and would unify the object model
with the CLOS that `print.lisp` and the conditions already use.

**Relationship to Epic D.** This epic has two separable layers, and they must
not be conflated:

1. **Types as classes** (`defstruct` → `defclass`) — `typed-vector`,
   `column`, `data-frame`, `grouping`. This layer is **already required by
   Epic D** (the ABCL spike, `ABCL.md`: `defclass` is the verified fix for the
   `make-instance` failure). It lands regardless of Epic F.
2. **Verbs as generic functions** (`defun` → `defgeneric` + `defmethod`).
   This is the genuinely new scope, built *on top of* layer 1.

So Epic F is a superstructure on Epic D's foundation: land Epic D first
(green matrix), then convert verbs. The public call syntax `(select df "x")`
is unchanged — generic functions are functions — so this is an *addition* to
the public surface, not a breaking change (contrast D-NAMING). The 13 public
verbs: `select`, `drop-columns`, `rename-columns`, `add-column`, `mutate`,
`filter`, `slice`, `head`, `tail`, `rbind`, `cbind`, `group-by`, `aggregate`.

Open questions when it is picked up:
- **F1. Scope of genericization.** All 13 public verbs, or a subset?
  *Recommendation: all 13 — a partial genericization is a confusing
  half-state.*
- **F2. Internal helpers.** Do `df-copy-column`, `df-subset-rows`,
  `concatenate-columns`, `column-from-producer`, `rbind-target-columns` stay
  plain functions? *Recommendation: yes — not public, no dispatch need, and
  they are per-row/per-element hot paths where dispatch overhead is wasted.*
- **F3. Accessors.** `:reader`/`:accessor` slots vs keep the hand-written
  `slot-value` functions? The hand-written style exists for portability;
  `:reader` is standard and should be portable, but ECL/ABCL must be
  verified. *Recommendation: decide after a portability spike.*
- **F4. Construction.** With `defclass`, `:initarg` + `make-instance` becomes
  available — keep the `%make-*` no-arg + `setf` pattern, or adopt initargs?
  (The ECL caveat was about *structs*; initargs on defclass is different —
  verify.)
- **F5. Extensibility contract.** Is generic-ness **public API** (document:
  "users may subclass and add methods") or an **internal implementation
  detail**? This determines how much documentation/tests around subclassing we
  owe.
- **F6. Sequencing vs Epic D.** Does Epic F subsume Epic D, or is Epic D
  landed first? *Recommendation: land Epic D first (the ABCL fix,
  independently valuable), then Epic F as a separate epic.*
- **F7. Dispatch sites.** Do the `rbind`/`filter`/`cbind` internal
  `typep`/`cond` ladders (`rbind-target-columns`, the function-vs-mask branch
  in `filter`, the column/cons/sequence branch in `cbind`) become method
  specialization, or stay as-is inside the methods?
- **F8. Portability gate.** Every generic verb needs a 4-impl green matrix
  (SBCL/ECL/CCL/ABCL) before landing; `defgeneric`/`defmethod` is ANSI but
  ECL's and ABCL's CLOS both have sharp edges (the ABCL `make-instance`
  failure is one). *Recommendation: convert verbs one at a time, each verified
  against the matrix.*

- *Recommendation for when resumed: F6 first — Epic D (defclass) is the
  foundation and the ABCL fix; Epic F (generic verbs) is the superstructure.
  Resolve F1–F8 and Q9/Q10 (see the checklist below), then convert one verb
  at a time.*

### Epic F decision checklist (resolve before implementing)

All items are **RESOLVED**: the recommendations in the table below were
approved as-is, and the F3/F4 spike (all four impls) confirmed the slot-option
+ keyword-initarg pattern. Implementation is complete: the suite is 200/200
on SBCL/ECL/CCL/ABCL.

| # | Decision | Recommendation | Evidence / notes |
|---|----------|----------------|------------------|
| F1 | Scope of genericization | **RESOLVED: all 13 public verbs** (`select`, `drop-columns`, `rename-columns`, `add-column`, `mutate`, `filter`, `slice`, `head`, `tail`, `rbind`, `cbind`, `group-by`, `aggregate`) — a partial genericization is a confusing half-state. | Public call syntax `(select df "x")` is unchanged. |
| F2 | Internal helpers | **RESOLVED: stay plain functions** — `df-copy-column`, `df-subset-rows`, `concatenate-columns`, `column-from-producer`, `rbind-target-columns`. Not public, no dispatch need, and per-row/per-element hot paths where dispatch overhead is wasted. | Keeps the conversion focused on the public verb set. |
| F3 | Accessors | **RESOLVED (spike, all four impls)** — adopt `:reader`/`:accessor` slot options. Spike verified `:reader`/`:accessor` on SBCL/ECL/CCL/ABCL (all four construct and pass 200/200); the hand-written accessors are gone. | Spike: `/tmp/spike.lisp` — all four impls OK. Auto-generated accessors carry no docstring; important docstrings kept as comments. |
| F4 | Construction | **RESOLVED (spike, all four impls)** — adopt `:initarg` + `make-instance` with keyword initargs. Spike verified `make-instance` with keyword initargs (including a required initarg) on SBCL/ECL/CCL/ABCL; the `%make-*` helpers are gone. | Spike: `/tmp/spike.lisp` — all four impls OK. |
| F5 | Extensibility contract | **RESOLVED: public API** — document "users may subclass `data-frame` and add methods" and add a subclass test. The whole point of Epic F is extensibility; an undocumented contract is a footgun. | Documentation + one FiveAM test in `tests/dataframe-tests.lisp`. |
| F6 | Sequencing vs Epic D | **RESOLVED** — Epic D (defclass) landed first (`dcac864`, ABCL green). Epic F is purely the superstructure. | No further action. |
| F7 | Dispatch sites | **RESOLVED: stay as-is inside the methods** — the `rbind`/`filter`/`cbind` internal `typep`/`cond` ladders (`rbind-target-columns`, the function-vs-mask branch in `filter`, the column/cons/sequence branch in `cbind`) are internal implementation details, not dispatch points. | Do not over-engineer specialization. |
| F8 | Portability gate | **RESOLVED (deviation, user-approved)** — convert one verb at a time, each verified before landing, **SBCL-only testing** for the first version (the other three impls are ignored). The 4-impl matrix gate applies once the first version lands. | Start with `select` as the proof-of-concept. |
| Q9 | Print header format | **RESOLVED: keep `"NAME (TYPE)"`** — no upcasing, no format change. | Current code already matches; no change needed. |
| Q10 | Fixture name casing | **RESOLVED: keep the keyword fixture** `(:name :group :height)` — no change. | Current code already matches; no change needed. |

**First concrete step (done):** a proof-of-concept spike — `select` was
converted to `defgeneric` + `defmethod` (one method, the default frame),
verified green, and the remaining 12 verbs were then converted one at a time,
each verified. The suite is 200/200 on SBCL/ECL/CCL/ABCL. The F3/F4 spike
(slot options + keyword initargs) is then done and the four classes were
converted to slot options + keyword initargs.

---

## Cross-cutting / meta

- **M1. Release scope.** RESOLVED (via Q8): "columns by string **or** number"
  ships as one release; positional access is kept in Epic A for the core
  `df-column` accessors. Wider verb coverage can be a follow-on.
- **M2. Backward-compat policy.** RESOLVED → break, don't coerce: no backwards
  compatibility is required until 1.0.0 (we are at 0.2.0). See D-NAMING.
- **M3. Documentation.** RESOLVED → done with the D-NAMING conversion
  (`4b89563`): `AGENTS.md` conventions/Current state, `SKILLS.md` and
  `examples/demo.lisp` all describe/uses the strings-only model; `README.md`
  needed no name call sites.
- **M5. NA representation for `as-list-of-lists`.** RESOLVED → **Option 2**
  (`2298f71`): the function returns a list of `(VECTOR . NA-MASK)` pairs —
  the vector keeps the type's filler at NA slots and the mask (NIL when the
  column has no NAs) records missingness exactly; the mask is a copy, so the
  result never aliases the input frame. The reconstruction path is
  `make-column` with the new `:na-mask` keyword (the mask alone decides
  missingness; a NIL at an unmasked slot of an `:object` column is a value).
  Rejected alternatives: Option 1 (return lists — loses the typed-vector
  representation), Option 3 (keep vectors, document the lossy filler — a
  documented footgun), Option 4 (widen numeric columns to `t` — drops the
  typed promise), and numbered NA sentinel symbols (`*NA:1*`…`*NA:5*` — the
  mask plus column identity already record *where* and *which*, and sentinels
  cannot live in typed numeric vectors). Demo: `df-na-demo` in
  `examples/demo.lisp`.
- **M6. Name of the exported `row` function.** RESOLVED → renamed to
  **`df-row`** with the D-NAMING conversion (no compat required before
  1.0.0). The hardening bundle documented the NA hazard on
  `col-data`, the `agg-token` invariant, and the `filter` function-path cost
  in docstrings (no behaviour change).

---

### Suggested order (recommendation, not a decision)
1. **Epic A** (column names → strings; lenient; case-sensitive; core numeric
   access) — the foundation. ✅ DONE.
2. **Epic C** (`aggregate`, redone on the string-name model) — unblocks the 5
   gated tests. ✅ DONE.
3. **Epic D** (ABCL support) — implementation compatibility; independent of
   the name/label work. ✅ DONE (`dcac864`): `defstruct` → `defclass`; ABCL
   197/197. Findings in `ABCL.md`.
4. **Epic F** (CLOS verbs: generic functions over classes) — superstructure
   on Epic D's defclass foundation. ✅ Landed: all 13 verbs are `defgeneric` +
   `defmethod`; the four classes use slot options + keyword initargs; 200/200
   on SBCL/ECL/CCL/ABCL.
5. **Epic B** (row labels) — later, separate release(s). ⏸ PARKED (confirmed).
6. **Epic E** (data frame → numerical arrays) — ⏸ PARKED (user decision).

**Epic F is landed** — all 13 verbs are generic functions; F1–F8 and Q9/Q10
are RESOLVED (see the Epic F decision checklist above). B1–B5 and E1–E4 remain
open but deferred until the corresponding epics are un-parked.
(Q1–Q8, C1–C7, D1–D3, M1–M3 & M5–M6 are resolved; see A.1–A.5, Epic C,
Epic D, and D-SCOPE/D-NAMING above.)
