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
- Test framework: **FiveAM**.
- License: MIT. Version: `0.1.0` (see `cl-dataframe.asd`).
- No external dependencies; `:depends-on ()` for the main system,
  `("cl-dataframe" "fiveam")` for the test system.

## Directory layout

```
cl-dataframe.asd          System definition (src/ + tests/ systems).
src/
  package.lisp            Package definition (defpackage cl-dataframe / cdf).
  types.lisp              Type specs + the typed-vector storage primitive.
  column.lisp             The column type (named typed vector + NA mask).
  dataframe.lisp          The data-frame type + core accessors/conditions.
  verbs.lisp              R-style operations (select/filter/mutate/.../aggregate).
  print.lisp              R-style tabular printing + print-object methods.
examples/demo.lisp        A tour of the API; defines (df-demo).
tests/
  package.lisp            defpackage cl-dataframe/tests (uses fiveam).
  dataframe-tests.lisp    The FiveAM test suite.
  run.lisp                Entry point that loads Quicklisp, runs tests, sets exit status.
```

The `.asd` loads `src/` files **serially** in this dependency order:
`package → types → column → dataframe → verbs → print`. Keep new `.lisp` files
registered in `cl-dataframe.asd` in an order that respects that layering.

## How to build and test

Quicklisp lives at `~/quicklisp` (setup at `~/quicklisp/setup.lisp`). Two
implementations are installed here: **SBCL** (`/opt/local/bin/sbcl`) and
**ECL** (`/opt/local/bin/ecl`).

Run the full test suite (sets process exit status 0 on success, 1 on failure):

```sh
# SBCL
sbcl --non-interactive --load tests/run.lisp

# ECL (note: --eval, not -e)
ecl --eval '(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))' \
    --eval '(ql:quickload :cl-dataframe/tests :silent t)' \
    --eval '(if (cl-dataframe/tests:run-all) (uiop:quit 0) (uiop:quit 1))'
```

Run the demo from a REPL:

```lisp
(ql:quickload :cl-dataframe)
(in-package :cl-dataframe)
(df-demo)            ;; defined in examples/demo.lisp
```

Always recompile after changing any `src/*.lisp`; stale `.fas`/`.fasl` in `src/`
can mask source changes. See "Build artifacts" below.

## Known issue: the suite currently does not compile

Both SBCL and ECL currently fail to compile `src/verbs.lisp` because
`rbind` (and the code it forces through the compiler) binds the symbol `t` as an
ordinary lambda parameter (`#' (lambda (t) …)` in the `rbind` mapcar).
`t` is a defined constant in CL and **cannot** appear in a lambda list; this
aborts compilation. Rename that loop variable (e.g. to `more`/`target`) to fix.
Until then, `ql:quickload :cl-dataframe/tests` errors and no test runs. Treat any
task that requires a green build as blocked on this fix.

## Coding conventions

- **Every public function gets a one-line docstring** (the string in the
  `defun`/`defmethod`/`defstruct` form). Match the existing terse, declarative
  style (e.g. "Return a new frame containing only the named columns of DF.").
- **File headers** are `;;;; path/name.lisp` followed by a prose comment on the
  module's purpose. Keep them.
- **Names**: use hyphenated, SCREAMING-CONV for nothing; the code uses
  hyphenated symbols in mixed case as written (`df-column`, `col-ref`,
  `infer-type`, `column-length-mismatch`). Public verbs are lowercase
  (`select`, `filter`, `mutate`, `aggregate`).
- **Frame names are normalized to symbols** at construction; accept both symbols
  and strings at the public API and convert with `string-to-symbol`
  (see `df-column`, `select`, `group-by`).
- **Whitespace is not significant (in code).** The Common Lisp reader discards
  all whitespace *between tokens* — spaces, tabs, and newlines all collapse to a
  single gap, so `(foo bar)` and `(foo  bar)` are the *same* form. Consequence
  for editing: when matching or replacing text, do **not** treat a run of
  whitespace as meaningful; a match is correct regardless of spacing, and the
  project convention is 2-space indentation (treat any run of more than two
  spaces as two). Caveat: whitespace **inside string literals** *is* significant
  (`"a b"` ≠ `"ab"`) — that affects string content, not token matching.
- **Do not bind `T` or `NIL` as ordinary variables.** They are *defined
  constants* in Common Lisp, so they may not appear in a lambda list, and
  rebinding them with `let`/`setf`/`defvar` is at best an error and at worst
  silently miscompiles (SBCL folds the constant). Never write
  `(let ((t …)) …)` or use `nil`/`t` as a loop or accumulator name; choose a
  real name such as `result`, `acc`, `flag`, or `ok`.
- **Immutability**: verbs return **new** data frames; they must not mutate the
  input frame or its columns. `cbind` is the one exception — it rebuilds but
  operates on a copy. Preserve this contract when adding verbs.
- **Error signaling**: use the existing conditions `column-length-mismatch`
  and `unknown-column` (defined in `dataframe.lisp`) where applicable; otherwise
  `error` with a `~A` format string.
- **Tests**: add FiveAM tests in `tests/dataframe-tests.lisp` using the canonical
  `iris-frame` fixture (NAME/GROUP/HEIGHT). One `test` per behavior, grouped by
  section with `;;; ---` separators. Prefer `(is …)` and `(should-error …)`.

## Portability caveats (do not "fix" these — they are intentional)

The code targets the MacPorts **ECL** and **SBCL** builds used in this
environment and deliberately avoids several features:

- **No `defstruct` slot options** (`:accessor`, `:type`, `:initform`,
  `:readers`, `:writers`, …). They are not accepted by every build, so structs
  are plain and accessors are hand-written with `slot-value` / `setf`
  (see `column.lisp`, `dataframe.lisp`, `verbs.lisp`). If you add a struct,
  add hand-written accessors too.
- **No `loop` macro** (ECL's `loop` is limited; its `when … thereis` is
  rejected). Use standard sequence/list forms (`dotimes`, `dolist`, `mapcar`,
  `reduce`, `maphash`).
- **No non-standard predicates** like `charp` / `single-float-p`; the code
  builds them from `typep` (`is-char`, `is-single-float` in `types.lisp`).
  Reuse those helpers rather than reaching for `charp`.
- **No `t` in lambda lists** (see the known issue above).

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
stored vectors are homogeneous.

## Build artifacts

`src/*.fas` (ECL) and `src/*.fasl` (SBCL) are **compiled output, not source**.
They are **untracked** (see `git status`) and should not be committed. There is
no `.gitignore` yet; add one for `*.fas`/`*.fasl` if/when committing. Delete
stale `.fas`/`.fasl` before a build if a source file fails to recompile.

## Where to look first

- Add a new operation → `src/verbs.lisp`, register nothing extra, add a test.
- Change storage/coercion/NA → `src/types.lisp`, `src/column.lisp`.
- Change the frame shape or errors → `src/dataframe.lisp`.
- Change display → `src/print.lisp` (keep NA → `"NA"` and the
  `NAME (TYPE)` header convention).
- Public surface → `src/package.lisp` (`:export`). Add new public names there.
