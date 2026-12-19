-*- mode: markdown-ts-mode -*-

# AGENTS.md

Guidance for AI coding agents working in this repository.

## Project

**cl-dataframe** is a columnar, typed-vector data frame for Common Lisp, in the
spirit of R data frames: an ordered list of equal-length *typed columns*
(vectors), each addressed by a name, plus a small set of R-style *verbs*
(select, filter, mutate, slice, rename, rbind/cbind, group-by/aggregate).

- Language: **ANSI Common Lisp** (no implementation-specific extensions beyond
  the portability caveats below).
- Build tool: **ASDF** via **Quicklisp**.
- Test framework: **FiveAM** (version `fiveam-20241012-git`, package
  `IT.BESE.FIVEAM`).
- License: MIT. Version: `0.3.0` (see `cl-dataframe.asd`).
- No external dependencies; `:depends-on ()` for the main system,
  `("cl-dataframe" "fiveam")` for the test system.

## Directory layout

```
cl-dataframe.asd          System definition (src/ + tests/ systems).
ROADMAP.md                Open design questions and future epics.
SKILLS.md                 Reusable step-by-step recipes.
demo-data-sci-ex.lisp     Scratch/experimentation file for data-sci work in SLIME.
.gitignore                Excludes *.fas / *.fasl and other artifacts.
src/
  package.lisp            Package definition (defpackage cl-dataframe / cdf).
  types.lisp              Type specs + the typed-vector storage primitive.
  column.lisp             The column type (named typed vector + NA mask).
  dataframe.lisp          The data-frame type + core accessors/conditions.
  verbs.lisp              R-style operations (select/filter/mutate/.../cbind/rbind).
  print.lisp              R-style tabular printing + print-object methods.
examples/
  demo.lisp               A tour of the API; defines (df-demo).
  run.lisp                Standalone runner for the demo (SBCL).
  Makefile                `make demo` — runs the demo via run.lisp.
  README.md               How to run the demo.
tests/
  package.lisp            defpackage cl-dataframe/tests (uses fiveam).
  dataframe-tests.lisp    The FiveAM test suite.
  run.lisp                Entry point that loads Quicklisp, runs tests, sets exit status.
  Makefile                test-sbcl / test-ecl / test-ccl / test-abcl (default test-all); verbose, serial.
  fiveam-progress.py      Reusable parser for FiveAM's explain! output.
  fiveam-progress.md      Documentation for the parser.
```

The `.asd` loads `src/` files **serially** in this dependency order:
`package → types → column → dataframe → verbs → print`. Keep new `.lisp` files
registered in `cl-dataframe.asd` in an order that respects that layering.

## Build & test status (current)

The suite **compiles and runs** on multiple implementations. Latest full runs
(`rm -f src/*.fas src/*.fasl`, then `<impl> --load tests/run.lisp`; SBCL adds
`--non-interactive`):

| Impl  | Binary                 | Result    | Status |
|-------|------------------------|-----------|--------|
| SBCL  | `/opt/local/bin/sbcl`  | **200/200** | Green — primary; Epic F landed (13 verbs → `defgeneric`/`defmethod` + slot options/keyword initargs), verified with `tests/fiveam-progress.py`. |
| ECL   | `/opt/local/bin/ecl`   | **200/200** | Green — Epic F landed. |
| CCL   | `/opt/local/bin/ccl64` | **200/200** | Green — Epic F landed. |
| ABCL  | `/opt/local/bin/abcl`  | **200/200** | Green — Epic F landed. |

- **SBCL/ECL/CCL/ABCL: 0 FAILED, 0 ERRORED (200/200).** Since the
  152/152 baseline, four reviewed-and-committed change sets landed (each with
  regression tests, each verified to fail against the pre-change source):
  `17de4d0` (column-length-mismatch report + print-object tag), `c620b43`
  (`col-set!` reconciled with the `:object`-NIL model), `c057823` (`rbind`
  target validation), and `2298f71` (lossless `(vector . na-mask)` export from
  `as-list-of-lists` + `make-column :na-mask` reconstruction + `df-na-demo`).
- **Epic A is landed through A.5** (commits `4c209d8` + `493e0be` + `e25d113` +
  `e2df5c7` + `ad050ca`): `coerce-name` + `:test 'equal` everywhere, deterministic
  `group-by` ordering (`e2df5c7`), and 0-based positional access in
  `df-column`/`df-column-p` (`ad050ca`). `string-to-symbol` no longer exists —
  fully removed from `src/`; no dead code remains.
- **Epic C is landed** (aggregate re-enabled): `aggregate` and its 5 tests are
  live — `C1` name-building (string-only), `C2` per-column `fun` resolution with
  `:mean` default, `C3` SBCL `apply` workaround (`reduce`), `C4` NA-aware type
  inference in `make-column`, `C5` test typo (`#'+`), `C6` clean `agg-token`
  helper, `C7` `#+NIL` dropped. `#:aggregate` is no longer gated.
- **`tv-length`/`tv-coerce` are defined** (`types.lisp`), so the older
  "exported but undefined" note is resolved.
- **ABCL is green (Epic D landed, `dcac864`).** The four `defstruct`s are now
  plain `defclass`es. ABCL's `make-instance` has no method for
  `STRUCTURE-OBJECT`, so the old structs could not be instantiated (38/84);
  with `defclass` they construct normally — 200/200. See `ABCL.md`.
- **D-NAMING conversion is landed** (this change set): `coerce-name` is
  strings-only (symbols error), `row` is renamed to `df-row` (M6), Q2 is
  moot, and the tests/demo/docs are converted. Suite is 200/200 on
  SBCL/ECL/CCL/ABCL; the conversion is enforced by
  `naming/strings-only-symbols-rejected`.

The earlier "76/76, 0 errored", "129/129", and "69/73, 4 FAILED" statuses are
obsolete — superseded by the Epic A work and the post-review fix sets.

## How to build and test

Quicklisp lives at `~/quicklisp` (setup at `~/quicklisp/setup.lisp`). Four
implementations are installed here: **SBCL** (`/opt/local/bin/sbcl`),
**ECL** (`/opt/local/bin/ecl`), **CCL** (`/opt/local/bin/ccl64`), and
**ABCL** (`/opt/local/bin/abcl`). `tests/run.lisp` self-loads Quicklisp, so
every implementation runs the same way via `--load` (SBCL adds
`--non-interactive`). `tests/Makefile` wraps each as `test-sbcl` / `test-ecl` /
`test-ccl` / `test-abcl`; `make` (`test-all`) runs all four and "honestly
fails" (propagates the first non-zero exit).

> **Status today:** SBCL, ECL, CCL and ABCL are all green (**200/200**).
> Epic F is landed (13 verbs → `defgeneric`/`defmethod` + `:reader`/`:accessor`/`:initarg`
> slot options + keyword initargs). Verification runs on **SBCL** as the reference;
> ECL, CCL and ABCL are the other green targets.

Run the full test suite (sets process exit status 0 on success, non-zero on
failure):

```sh
# SBCL (primary)
sbcl --non-interactive --load tests/run.lisp

# ECL / CCL / ABCL (each: <impl> --load tests/run.lisp)
ecl   --load tests/run.lisp
ccl64 --load tests/run.lisp
abcl  --load tests/run.lisp
```

Pipe through the progress parser for a compact summary:

```sh
sbcl --non-interactive --load tests/run.lisp 2>&1 | python3 tests/fiveam-progress.py
sbcl --non-interactive --load tests/run.lisp 2>&1 | tee /tmp/full.txt >/dev/null
python3 tests/fiveam-progress.py --ci /tmp/full.txt   # machine/CI-oriented
```

Run the demo from a REPL:

```lisp
(ql:quickload :cl-dataframe)
(in-package :cl-dataframe)
(df-demo)            ;; defined in examples/demo.lisp
```

Always recompile after changing any `src/*.lisp`; stale `.fas`/`.fasl` in `src/`
can mask source changes. See "Build artifacts" below.

## Work done so far

A series of fixes moved the suite from "does not compile" to "76/76 passing, 0
errored". These are **committed** (working tree clean).

- **`rbind` build blocker** — the `mapcar` in `rbind`/`cbind`'s
  `concatenate-columns` bound the constant `t` as a lambda parameter; renamed to
  `target`.
- **`cbind` paren bug** — a missing/extra paren that aborted compilation;
  corrected by hand.
- **`aggregate`** — re-enabled under Epic C (see *Current state*): the function
  and its 5 tests are live on SBCL/ECL/CCL/ABCL (200/200).
- **FiveAM `is` calls** — all rewritten to the correct
  `(is (equal EXPECTED ACTUAL))` signature; paren balance fixed across all 9
  source files.
- **FiveAM string-to-symbol `%run`** — resolved so tests execute at runtime.
- **Two build blockers in the type table & construction (Parts 1 & 2):**
  - *Part 1* — the type table returned 2-element lists instead of symbols;
    `(cdr pair)` → `(cadr pair)` in `src/types.lisp`.
  - *Part 2* — `make-instance` with keyword initargs was rejected on this
    ECL (the defstruct era); every struct was built with a **no-arg constructor
    plus `setf` on `slot-value`** (via `%make-*` helpers). This also exposed a
    `:initial-element` bug for float columns, fixed with a
    `%column-initial-element` helper used at every `make-array` site.
    **Superseded by the Epic F spike** (see below): with `defclass` +
    `:initarg`, keyword initargs work on SBCL/ECL/CCL/ABCL, and the
    `%make-*` helpers are gone.
- **Name normalization** — `make-column`/`df-column` now normalize frame names
  to symbols via `string-to-symbol` (`column.lisp`), so verbs that compare by
  symbol match names given as strings.
- **`column-from-producer` `:type`** — `&optional` → `&key`, with a guard so a
  `nil` type is omitted rather than stored as the literal `NIL`.
- **`coerce-value`** — rewritten from `etypecase` to `cond` with `eq` on the
  type **name**: `etypecase` dispatches on the runtime *type* of its argument,
  but the argument is a type *specifier* (a symbol/list), so it must dispatch on
  the name.
- **`infer-type`** — normalizes vector inputs to lists at the single source, so
  callers can pass a vector or a list.
- **`df-shape`** — returns `(list rows cols)` (a two-element list), not a
  cons, to match R's `dim()`.
- **`filter`** — both return branches now wrap their row list in
  `(df-subset-rows df …)` so the function returns a **data frame**, not a raw
  index list.
- **`concatenate-columns` (`rbind`/`cbind`)** — a `(incf pos n)` lived outside
  the `let` that bound `n`; moved inside the binding.
- **`cbind` copy-on-modify** — `cbind` previously rebuilt via
  `(setf (df-columns df) …)` on the input frame, a real immutability violation
  (the documented "exception"). It now accumulates the result in a local list
  built with `append` (which copies) and returns a fresh frame via
  `make-data-frame`; the input frame and its columns are left untouched. A test
  in `tests/dataframe-tests.lisp` (the `cbind` test) asserts this.
- **Grouping accessors exported** — `#:grouping-keys`, `#:grouping-df`,
  `#:grouping-groups` added to `:export` in `src/package.lisp`.
- **`should-error`** — defined as a ~12-line local macro in the test file (FiveAM
  20241012-git does not provide it). See the *Common gotchas* section for the
  backquote subtlety that took several iterations.
- **`MUTATE/REPLACE`** — an unbalanced `let*` (unbound `OUT`) in the test body;
  rebalanced.
- **Tooling** — `tests/Makefile` (three targets), `examples/Makefile` +
  `examples/run.lisp` + `examples/README.md`, and `tests/fiveam-progress.py`
  (with `fiveam-progress.md`) created.

### Resolved tests (the former 4 FAILED — all green)

All four deferred assertion failures are resolved test-side; the suite is
now **76/76, 0 FAILED, 0 errored**.

| Test | Was | Resolution |
|------|-----|------------|
| `TYPE-INFERENCE/MIXED-INTEGER` | expected `:integer`, got `:fixnum` | Expect `:fixnum` — `10000000000` is a fixnum on 64-bit (correct as-is). |
| `TYPE-INFERENCE/OBJECT` | expected `:object`, got `:string` | Expect `:string` — R-style widening by design. |
| `DF/FROM-LIST-OF-LISTS-AUTO-NAMES` | names come back as `CL-DATAFRAME::COL1` (interned, upcased symbols) | Compare the **string** names via `(mapcar #'symbol-name (df-names df))` against `'("COL1" "COL2")`; a bare `equal` to `'(col1 col2)` can never match (package + case). |
| `DF/AS-LIST-OF-LISTS` | returns a `T`-element `SIMPLE-VECTOR` per column, test expected a list | Keep the vectors; compare element-wise with `(every #'equal '("a" …) …)` instead of a whole-vector `equal`. |

The two type-inference resolutions were test-side (expect the actual value).
The two representation resolutions kept the source behavior and adjusted the
tests. All four are committed.

### Current state (high level)

- **Epic A is landed through A.5** (commits `4c209d8` partial + `493e0be`
  `mutate` + `e25d113` `group-by` + `e2df5c7` deterministic `group-by` ordering +
  `ad050ca` positional access). `coerce-name` (`column.lisp`) is the single
  name-normalisation site and is used in `make-column`, `df-column`,
  `make-data-frame`, `rename-columns`, `df-without-columns`, `add-column`,
  **`mutate`/`group-by`** and `aggregate`. `df-names` returns a **list of
  strings** (decision **D-REPR**, enforced by the `df/names-is-a-list` test).
- **D-NAMING is landed** — names are **strings only**: `coerce-name` errors on
  anything non-string (the pre-1.0 lenient symbol coercion is removed; no
  backwards compatibility is required until 1.0.0), and the exported row
  accessor is **`df-row`** (renamed from `row`, M6). Enforced by the
  `naming/strings-only-symbols-rejected` test.
- **Epic C is landed** — `aggregate` and its 5 tests are live: `aggregate` uses
  string-only name-building (`format nil "~A-~A" …`), per-column `fun` resolution
  (`resolve-agg-fun`, default `:mean` for absent columns), a clean `agg-token`
  naming helper, and NA-aware type inference (`make-column` infers from
  non-missing values). Since then: `17de4d0` (error-report + print-object
  fixes), `c620b43` (`col-set!` NA-model reconciliation), `c057823` (`rbind`
  target validation), `2298f71` (lossless NA export + `:na-mask`
  reconstruction) — each with a regression test.
- **Epic D is landed** (`dcac864`) — the four `defstruct`s (`typed-vector`,
  `column`, `data-frame`, `grouping`) are now plain `defclass`es, which fixes
  ABCL (its `make-instance` has no method for `STRUCTURE-OBJECT`); the suite is
  200/200 on SBCL/ECL/CCL/ABCL. `tv-data`/`tv-type` were hand-written
  `slot-value` accessors; see Epic F below for the current slot-option pattern.
  See `ABCL.md`.
- **Epic F is landed** — the 13 public verbs (`select`,
  `drop-columns`, `rename-columns`, `add-column`, `mutate`, `filter`, `slice`,
  `head`, `tail`, `rbind`, `cbind`, `group-by`, `aggregate`) are now `defgeneric`s
  with default methods on the plain `data-frame` class. Public call syntax is
  unchanged; internal helpers (`df-copy-column`, `df-subset-rows`,
  `concatenate-columns`, `column-from-producer`, `rbind-target-columns`) stay
  plain functions. Extensibility is public API: users may subclass
  `data-frame` and add methods (see `README.md`, and the
  `extensibility/subclass-adds-method` test). The suite is 200/200 on all four
  implementations (SBCL/ECL/CCL/ABCL).
- **Epic F spike — slot options + keyword initargs adopted** (F3/F4 resolved):
  `:reader`/`:accessor`/`:initarg` slot options and `make-instance` with
  keyword initargs were verified on SBCL/ECL/CCL/ABCL (all four pass 200/200),
  so the four classes (`typed-vector`, `column`, `data-frame`, `grouping`) now
  use slot options and keyword initargs. The hand-written accessors and the
  `%make-*` no-arg + `setf` helpers are gone; `make-instance` with keyword
  initargs is the construction pattern. Auto-generated accessors carry no
  docstring (the `:documentation` slot option is accepted but does not
  propagate to the accessor functions on any of the four impls), so the
  important docstrings (e.g. the `col-data` NA-mask warning) are kept as
  comments.
- **`tv-length`/`tv-coerce` defined**.

## Known latent issues (not yet a failing test)

- **`cbind` paren bug — RESOLVED.** The `setf` now sits inside the inner `let`
  and the stray `)` was dropped; `cbind` builds a new frame correctly (3-col
  result from a 2-col frame + 1 new column, input untouched). The `cbind` test
  passes (suite 129/129 at the time; 200/200 now).
- **`mutate` / `group-by` name migration — RESOLVED.** Both now use
  `coerce-name` + `:test 'equal` (commits `493e0be`, `e25d113`); the
  `mutate/replace` and `mutate/add-and-replace` errors are fixed. The
  `string-to-symbol` function they used has since been fully removed from
  `src/`.
- **`#:aggregate` — RESOLVED (Epic C).** `aggregate` is re-enabled (no `#+NIL`)
  and its 5 tests are live; `#:aggregate` remains `:export`ed and now works.
- **`tests/run.lisp` header — RESOLVED.** The stale "Roswell / `ros run`"
  mention was removed; the header describes only the SBCL + `~/quicklisp`
  invocation.

## Working rules & approach

These are the ground rules established during the build-repair effort. They
govern how changes are proposed, reviewed, and verified.

**Scope discipline.**
- **Fix ERRORED tests before FAILED tests.** A crash/error in a test blocks the
  build or a whole section; assertion mismatches (FAILED) are deferred until the
  build is green.
- **All four implementations are green and in scope.** SBCL remains the
  reference, but ECL, CCL and ABCL are all verified green (200/200) and are
  part of the matrix; do not chase ECL/CCL/ABCL-specific build failures in
  isolation — run the full matrix and report per-implementation results.
- **Don't re-edit test forms the user fixed.** The user fixes test-side typos
  themselves (e.g. the six keyword-form corrections in
  `dataframe-tests.lisp`). Only touch the test file when explicitly asked
  (e.g. adding the `should-error` macro).
- **Exclude known design items.** The auto-names test (`df/from-list-of-lists-
  auto-names`) encodes mixed representations and is left for a design decision.
  The `aggregate` keyword form was resolved under Epic C (string names).
- **Multiple assertions per `test` are fine.** One `test` may contain several
  `(is …)` / `(should-error …)` calls.
- **Style: explicit and pedantic.** Prefer clear, thorough code over terse or
  clever idioms.
- **Makefiles must "honestly fail"** — propagate a non-zero exit code from the
  underlying SBCL run; never swallow it.

**Verification discipline.**
- Always `rm -f src/*.fas src/*.fasl` before a build so source changes take
  effect.
- Verify the result with `tests/fiveam-progress.py` (parse FiveAM's `explain!`
  output into pass/fail/errored counts) rather than eyeballing the raw report.
- For a subtle change, **diagnose the isolated root cause first** with a small
  `/tmp/*.lisp` script (load the system, reproduce, print the offending form /
  macroexpansion / value) *before* editing source, then apply the fix, then run
  the full suite to confirm no regression.
- When a macro is involved, **check the macroexpansion** before trusting it — the
  expansion, not the source, is what runs.

## Working style with the user

Two points govern how you work with the user in this repository:

- **Ask questions when you are not sure.** The user likes to help make
  decisions. When a choice is ambiguous — design, scope, trade-offs, a
  convention, or anything with more than one defensible answer — present the
  options with a recommendation and ask before implementing. Do not silently
  pick a design and proceed; surface the decision instead. Resolving open
  ROADMAP items (e.g. Epic F's F1–F8, Epic B's B1–B5, Epic E's E1–E4) is
  exactly the kind of question to put to the user, not to answer
  unilaterally.
- **Provide long, technical answers.** Do not worry about length. Explain
  what you did, why, and the reasoning behind it — trade-offs, file/line
  references, and the relevant code paths — in enough detail that the user
  can verify and learn from the explanation. Terseness is not a virtue here.

## Common gotchas (hard-won)

- **Macro args are RAW (unevaluated).** A `defmacro`'s parameters are bound to
  the *forms*, not their values. A `should-error` `type` arg written
  `'unknown-column` arrives as the 2-list `(quote unknown-column)`, **not** the
  symbol. Normalize with `(cadr …)` / a `consp`+`eq` check, or build the needed
  sub-form with `list` at expand time.
- **Backquote double-quotes a spliced symbol into a `quote`.**
  `` `(quote ,x) `` produces `''X` (a *list*), which `typep`/class checks reject
  as "unknown type specifier". Verified empirically: `(quote ,x)` → `''X`,
  `',x` → `''X`, `'',x` → `'''X`, `,x` → `'X`. To get a bare symbol in a
  `typep`/class position, either build it with `list`/splicing-as-data, or
  **evaluate an inner backquote as a whole before splicing**
  (`,(if … 't \`(typep ,c (quote ,type)))`), which is how the current
  `should-error` works.
- **`etypecase` cannot dispatch on a type *specifier*.** It dispatches on the
  *runtime type* of its arg, but a specifier like `'double-float` is itself a
  symbol — so dispatch on the **name** with `cond` + `eq` instead
  (`coerce-value`).
- **`T` / `NIL` are defined constants.** They may not appear in a lambda list,
  and binding them in `let`/`setf` miscompiles (SBCL folds the constant). Never
  name a variable `t`/`nil` — use `result`, `acc`, `flag`, `ok`, `target`.
- **`run` collides with FiveAM.** Defining `defun run` in the test package
  triggers a `SYMBOL-PACKAGE-LOCKED-ERROR`; pick another name.
- **SBCL constant-folding** can make a value look wrong in a check; defeat it
  with `(type-of x)` + a `symbol-name`/string comparison, or a named helper
  function, rather than a bare symbol comparison.
- **`equal` does not compare vector contents in this SBCL build.** Two
  content-identical `T`-element `SIMPLE-VECTOR`s report `equal` → `NIL`
  (whereas lists and strings compare fine), even though `map #'equal` shows the
  elements are equal. To compare a sequence/array against an expected value, use
  `(every #'equal EXPECTED ACTUAL)` rather than a whole-vector `equal`.
- **`with-output-to-string` does not rebind `*standard-output*` in this
  environment.** Verified empirically on this SBCL build: inside its body,
  `(eq s *standard-output*)` is `NIL`, so `(print df)` / `(format t ...)` escape
  to the terminal while the captured string stays empty. Capture output with an
  explicit stream instead — `(make-string-output-stream)` +
  `get-output-stream-string` — and pass the stream explicitly to
  `print`/`princ`/`print-data-frame` (this is what the print tests do).
- **No `while`, no `loop`, no `t`-in-lambda-list** (see *Portability
  caveats*). `:reader`/`:accessor`/`:initarg` slot options are fine — verified
  on SBCL/ECL/CCL/ABCL.

## Coding conventions

- **Every public function gets a one-line docstring** (the string in the
  `defun`/`defmethod`/`defclass` form). Match the existing terse, declarative
  style (e.g. "Return a new frame containing only the named columns of DF.").
- **File headers** are `;;;; path/name.lisp` followed by a prose comment on the
  module's purpose. Keep them.
- **Names**: hyphenated symbols in mixed case as written (`df-column`,
  `col-ref`, `infer-type`, `column-length-mismatch`). Public verbs are lowercase
  (`select`, `filter`, `mutate`).
- **Frame names are STRINGS ONLY** (decision **D-NAMING**, ROADMAP): a string
  passes through `coerce-name` unchanged (idempotent); a symbol or anything
  else **errors** — the pre-1.0 lenient symbol coercion has been removed (no
  backwards compatibility is required until 1.0.0; we are at 0.3.0). Names are
  compared **case-sensitively** with `:test 'equal`.
  `make-column`, `df-column`, `make-data-frame`, `rename-columns`,
  `df-without-columns`, `add-column`, `mutate`, `group-by` and `aggregate` all
  go through `coerce-name` + `:test 'equal`. When adding a name comparison,
  use `coerce-name` + `:test 'equal`. The exported row accessor is `df-row`
  (renamed from `row`, decision M6).
- **Whitespace is not significant (in code).** The Common Lisp reader discards
  all whitespace *between tokens* — spaces, tabs, and newlines all collapse to a
  single gap, so `(foo bar)` and `(foo  bar)` are the *same* form. Consequence
  for editing: when matching or replacing text, do **not** treat a run of
  whitespace as meaningful; a match is correct regardless of spacing, and the
  project convention is 2-space indentation (treat any run of more than two
  spaces as two). Caveat: whitespace **inside string literals** *is* significant
  (`"a b"` ≠ `"ab"`) — that affects string content, not token matching.
- **Do not bind `T` or `NIL` as ordinary variables.** See *Common gotchas*.
- **Construction style:** build class instances with `make-instance` and
  keyword initargs (e.g. `(make-instance 'column :name name :type spec
  :data vec :na-mask mask)`). The four classes use `:reader`/`:accessor`/`:initarg`
  slot options (verified on SBCL/ECL/CCL/ABCL). Do not reintroduce `%make-*`
  helpers or no-arg `make-instance` + `setf` on `slot-value`.
- **Immutability**: verbs return **new** data frames; they must not mutate the
  input frame or its columns. This holds for `cbind` too: it accumulates its
  result in a local list and builds a fresh frame (copy-on-modify), never
  `setf`-ing the input — the `cbind` test asserts the input frame and its
  column list are left untouched. Preserve this contract when adding verbs.
- **Error signaling**: use the existing conditions `column-length-mismatch`
  and `unknown-column` (defined in `dataframe.lisp`) where applicable; otherwise
  `error` with a `~A` format string.
- **Tests**: add FiveAM tests in `tests/dataframe-tests.lisp` using the canonical
  `iris-frame` fixture (NAME/GROUP/HEIGHT). One `test` per behavior, grouped by
  section with `;;; ---` separators. Prefer `(is …)` and `(should-error …)`.

## Portability caveats (do not "fix" these — they are intentional)

The code targets the MacPorts **ECL** and **SBCL** builds used in this
environment and deliberately avoids several features:

- **`defclass` slot options, generated accessors.** The four types
  (`typed-vector`, `column`, `data-frame`, `grouping`) use `:reader`/`:accessor`
  slot options (verified on SBCL/ECL/CCL/ABCL); accessors are auto-generated.
  Auto-generated accessors carry no docstring — keep the important docstrings
  (e.g. the `col-data` NA-mask warning) as comments. If you add a type, use
  `:reader`/`:accessor`/`:initarg` slot options and construct with keyword
  initargs.
- **No `loop` macro** (ECL's `loop` is limited; its `when … thereis` is
  rejected). Use standard sequence/list forms (`dotimes`, `dolist`, `mapcar`,
  `reduce`, `maphash`).
- **No `while`** (treat it as non-standard here); use `do` / `loop`-free forms.
- **No non-standard predicates** like `charp` / `single-float-p`; the code
  builds them from `typep` (`is-char`, `is-single-float` in `types.lisp`).
  Reuse those helpers rather than reaching for `charp`.
- **No `t` in lambda lists** (the `rbind` blocker, now fixed — do not reintroduce
  it).

## NA / missing values

- A missing value is the marker `*na*` (a unique list) in an `:object` column,
  or **`nil`** in any non-`:object` column.
- A column tracks NAs with an optional **NA mask**: a byte vector the length of
  the data, `1` at NA positions, `nil` when there are no NAs.
- Use `col-null-p`, `col-ref` (returns `nil` for NA), `col-set!`, and the
  `(setf col-ref)` form for NA-aware access. Never read `col-data` directly if
  NAs may be present — go through `col-ref` / `col-null-p`.

## Type system

Type specs (see `*all-types*` in `types.lisp`):
`:object :string :char :boolean :fixnum :integer :single-float :double-float`
(`:float` is an alias for `:double-float`). `infer-type` picks the most specific
fit; widening order is object > string > char > float > fixnum > integer >
boolean. `coerce-value`/`coerce-value-to-spec` do eager per-value coercion so
stored vectors are homogeneous. `coerce-value` dispatches on the type
**name** (a `cond`/`eq`), not on the runtime type of the specifier — see
*Common gotchas*.

`tv-make` (the typed-vector constructor in `types.lisp`) takes three
**required** arguments — `TYPE`, `SIZE` and `INITIAL-ELEMENT` — with no
defaults. `INITIAL-ELEMENT` always exists: `make-array` coerces it to the
element type, and an absent/nil default is valid only for the `:object`
(`t`) type, so it would error for every other type. An empty vector is
therefore `(tv-make :object 0 nil)`. There are no 1- or 2-arg forms.

## Build artifacts

`src/*.fas` (ECL) and `src/*.fasl` (SBCL) are **compiled output, not source**.
A `.gitignore` now excludes `*.fas` / `*.fasl` (and a few other artifact
extensions); delete stale `.fas`/`.fasl` before a build if a source file fails
to recompile. **SBCL also caches fasls under `~/.cache/common-lisp/`** (ASDF's
output directory), which the `cl_test_matrix` cleaner does *not* purge — after a
*class-structure* change (e.g. `defstruct` → `defclass`) a stale cached fasl can
signal "attempt to redefine the … class … incompatibly"; purge
`~/.cache/common-lisp/sbcl-*/…/cl-dataframe/` as well.

## Where to look first

- Add a new operation → `src/verbs.lisp`, register nothing extra, add a test.
- Change storage/coercion/NA → `src/types.lisp`, `src/column.lisp`.
- Change the frame shape or errors → `src/dataframe.lisp`.
- Change display → `src/print.lisp` (keep NA → `"NA"` and the
  `NAME (TYPE)` header convention).
- Public surface → `src/package.lisp` (`:export`). Add new public names there
  (and remove entries for deleted functions).
- Run/parse tests → `tests/run.lisp` + `tests/fiveam-progress.py`.
