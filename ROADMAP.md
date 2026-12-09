# ROADMAP — open questions and future epics

Working notes. Items here are **not decided**: each "Q" is a real choice left to
the user. A "recommendation" is *only* a suggestion to anchor the discussion, not
an assumption. This file tracks the *design* of future work; the *current build
state* lives in `AGENTS.md` (*Current state* / *Build & test status*).

**Current base (high level, as of the A.5 landing):**

- **Epic A is landed through A.5** (committed: `4c209d8` partial + `493e0be`
  `mutate` + `e25d113` `group-by` + `e2df5c7` deterministic `group-by` ordering +
  `ad050ca` positional access). `coerce-name` normalises a symbol-or-string to
  a **string** (Q1/Q4 resolved: `coerce-name`, `symbol-name` coercion) and is
  used in `make-column`, `df-column`, `make-data-frame`, `rename`,
  `df-without-columns`, `add-column`, `mutate` and `group-by`. `df-names`
  returns a **list of strings** (D-REPR decided and enforced by the
  `df/names-is-a-list` test).
- **A.1–A.5 are COMPLETE** — `string-to-symbol` is fully removed from `src/`,
  `cbind`'s paren bug is fixed, `group-by` ordering is deterministic across
  implementations, and core accessors accept a 0-based integer index
  (`df-column` / `df-column-p`, via the new `column-index-out-of-range`
  condition). See A.1–A.5 below.
- **Test status:** SBCL, ECL and CCL **142/142, 0 FAILED, 0 ERRORED** — green.
  ABCL is **38/84** — broken at construction (`make-instance` has no primary
  methods); deferred. The earlier `CBIND` / `MUTATE/REPLACE` /
  `MUTATE/ADD-AND-REPLACE` errors are all resolved.
- `tv-length` / `tv-coerce` are now **defined** (`types.lisp`); the earlier
  "exported-but-undefined" note is resolved. `#:aggregate` remains gated behind
  `#+NIL` (Epic C, paused).
- **No `aggregate`-rewrite work is in flight** (the earlier in-progress rewrite
  was reverted); only the partial Epic A landing exists. No `.old` backups are
  pending.

---

## DECISIONS (locked — enforced, do not re-litigate)

These are settled choices. Each is backed by a test so a future change is
caught rather than allowed to drift. *Do not* reopen these without an explicit
user request; they are requirements, not open questions.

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
- **Q2. Consequence of case-sensitive + keyword coercion.** With `:test
  'equal` (case-sensitive) **and** symbol coercion, a keyword and a lowercase
  string diverge: `:group` → `"GROUP"` will **not** find a column stored as the
  string `"group"`. Is that acceptable, or do we want case-insensitive
  lookups (upcase both sides before comparing, i.e. keep `equal` on
  up-cased names)?
  - *Recommendation: accept the divergence (true case-sensitivity, R-like);
    document it.*
- **Q3. Is lenient coercion permanent or a migration crutch?** Should the public
  API keep accepting symbols forever, or should symbol acceptance be dropped in
  a later release once callers migrate to strings?
  - *Recommendation: keep it as a permanent lenient convenience.*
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

## Epic B — Row labels / row access by string  **(PARKED — future epic)**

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

## Epic C — `aggregate`  **(PAUSED — resume against the Epic A model)**

The `aggregate` function and its 5 tests are gated behind `#+NIL`
(`verbs.lisp:383`; tests at 488, 499, 507, 513, 532). The in-progress rewrite
was reverted to keep the build green. Design notes preserved from that attempt
(to be redone on top of Epic A, where name-building simplifies to
`(format nil "~A-~A" name token)` — no `intern` / `symbol-name` /
`symbol-package`):

- **C1. Name-building.** Once names are strings, an aggregated column is simply
  `(format nil "~A-~A" (col-name tcol) token)` where `token` is the keyword's
  name or `"FN"` for an anonymous function. Drop the `symbol-package`/`intern`
  dance (it was the source of the earlier keyword/package mismatch).
- **C2. FUN resolution.** `fun` is a function, an aggregation keyword
  (`*aggregations*`: `:count :sum :mean :min :max`, `verbs.lisp:368`), or a
  hash table mapping column names → keyword/function; a column **absent** from
  the table falls back to the default `:mean` (confirmed by
  `aggregate/sum-and-count`). A helper resolves per-column; `functionp` must be
  checked **before** `gethash` so a function stored in the table is never
  (mis)compared against the keyword keys of `*aggregations*`.
- **C3. SBCL type-inference bug.** `aggregate/custom-function` errored at
  runtime with `SIMPLE-TYPE-ERROR … (VALUES-LIST 0)` when a user lambda using
  `apply` (e.g. `#'(lambda (xs) (apply #'+ xs 0))`) was `funcall`-ed. Not yet
  root-caused; reproduce in isolation before fixing. *Possible workaround:
  avoid the construct that trips SBCL's type inference, or
  `declare (type function)` guards.*
- **C4. NA-aware numeric inference.** `aggregate/ignores-na` needs a column of
  doubles-with-`*na*` to be recognised as numeric. Today `infer-type`
  (types.lisp:270) ignores only `nil`, so a value equal to `*na*` (a cons)
  widens the column to `:object` and it is then excluded as non-numeric. Fix
  options: (a) `make-column` infers its type from the **non-missing** values
  only; (b) `infer-type` also skips the `*na*` marker. Needs a decision + a
  regression check across the existing NA tests.
- **C5. Test typo.** `aggregate/custom-function`'s lambda is
  `(apply #'- xs 0)` but the comment and expected value (`30.0d0`) describe a
  **sum**; should be `(apply #'+ xs 0)`.
- **C6. `#'+`/`#'-`/`#'min`/`#'max` as aggregation functions** and the
  `fun-name` helper were part of the reverted draft; re-derive cleanly.
- **C7. Re-enable.** Drop the `#+NIL` on the function and on the 5 tests once
  C1–C6 are resolved, and confirm the suite returns to a green baseline.

---

## Cross-cutting / meta

- **M1. Release scope.** RESOLVED (via Q8): "columns by string **or** number"
  ships as one release; positional access is kept in Epic A for the core
  `df-column` accessors. Wider verb coverage can be a follow-on.
- **M2. Backward-compat policy.** Break existing symbol callers, or coerce
  them (lenient)? (Drives Q3 and the test churn in A.5.)
- **M3. Documentation.** When names become strings, update `AGENTS.md`
  ("Frame names are normalized to symbols …") and `README.md`/`examples/demo.lisp`
  call sites accordingly.
- **M4. `.old` review convention.** Per `AGENTS.md`, changes are proposed by
  writing `NAME.lisp.old` and leaving it for the user to delete on approval.
  RESOLVED — the `verbs.lisp.old` / `dataframe-tests.lisp.old` from the
  reverted `aggregate` attempt no longer exist (verified); no `.old` backups
  are pending.

---

### Suggested order (recommendation, not a decision)
1. **Epic A** (column names → strings; lenient; case-sensitive; core numeric
   access) — the foundation.
2. **Epic C** (`aggregate`, redone on the string-name model) — unblocks the 5
   gated tests.
3. **Epic B** (row labels) — later, separate release(s).

**Awaiting decisions on Q2, Q3, Q9, Q10, B1–B5, C1–C7, M2, M3 before
implementing.** (Q1, Q4–Q8, M1 and M4 are resolved; see A.1–A.5 above.)
