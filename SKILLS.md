# SKILLS.md

Reusable, step-by-step recipes for common tasks in **cl-dataframe**. Read
`AGENTS.md` first for conventions, portability caveats, the current build
status, the working rules, and the common gotchas. Each skill below is a
checklist, not prose.

>> **Current status:** the suite compiles and runs on **SBCL, ECL and CCL** —
> **197/197 passing, 0 FAILED, 0 ERRORED** (green). The `cbind` paren bug is
> fixed (the `setf` now sits inside the inner `let`). Epic A is landed through
> A.5 (`coerce-name` + `:test 'equal`, deterministic `group-by` ordering,
> 0-based positional access in `df-column`/`df-column-p`); Epic C is landed
> (`aggregate` re-enabled, 5 tests live). Since the 152/152 baseline, four
> reviewed change sets landed with regression tests: `17de4d0`
> (error-report + print-object), `c620b43` (`col-set!` NA-model
> reconciliation), `c057823` (`rbind` target validation), `2298f71`
> (lossless NA export + `:na-mask` reconstruction; see ROADMAP M5 and
> `df-na-demo`). `string-to-symbol` is fully removed from `src/`. **ABCL is
> broken** at struct construction (`make-instance` has no primary methods);
> deferred. Verification is on SBCL (reference) + ECL + CCL. See *Current
> state* / *Build & test status* in `AGENTS.md`.

---

## Skill: deprecated way to propose a change (the `.old` workflow)

An alternative way to offer a fix for review, use only when requested. 

1. Copy the original to a sibling: `cp path/FILE.lisp path/FILE.lisp.old`.
2. Apply the fix **directly to `FILE.lisp`** (one file at a time — do not
   batch-patch).
3. Build and verify (see *build & test*).
4. **Leave the `.old` file in place.** The user deletes it to approve
   (equivalent to commit). Do not delete it yourself.

## Skill: use the pi CL extensions (cl-parens / cl-package-lint / cl-test-matrix)

Three pi extensions support CL development here. They are installed as
pi packages (see `~/Desktop/Projects/HOUSEKEEPING-pi-packages.md`);
check `pi list` to confirm what is active.

1. **cl-parens** — reader-aware paren checking. Runs automatically:
   `write`/`edit` calls on `*.lisp` files are **blocked** when the result
   is unbalanced or has an unterminated string/`#|` comment. On-demand:
   use the `cl_check_parens` tool (argument: `path`) after external
   edits, or when a compile fails with an `end of file` READ error.
2. **cl-package-lint** — portability/style gate. Same automatic
   interception, blocking edits that introduce `loop`, `while`,
   `charp`/`single-float-p`, `defstruct` slot options,
   `make-instance` keyword initargs, or `t`/`nil` bindings. On-demand:
   use the `cl_lint_package` tool on a file or the whole `src` tree
   before committing.
3. **cl-test-matrix** — multi-implementation test runner. Use the
   `cl_test_matrix` tool instead of hand-running the four interpreters:
   it purges stale `*.fas`/`*.fasl`, runs `tests/run.lisp` on
   SBCL/ECL/CCL/ABCL, pipes through `tests/fiveam-progress.py`, and
   reports PASS/FAIL/SKIP/TIMEOUT per implementation. Expected today:
   SBCL/ECL/CCL PASS (197/197), ABCL FAIL (known, deferred).
   Optional arguments: `project`, `runner`, `parser`, `impls`,
   `clean` (default true), `timeoutMs`.
4. A blocked edit is **not applied** — fix the reported form and retry;
   the diagnostics name the line and the rule.
5. Manage the packages with `pi list`, `pi remove <source>`, and
   `pi update --extensions`; declarations live in
   `~/.pi/agent/settings.json` (add `--local` for project scope).

## Skill: build & test

1. Remove stale output first: `rm -f src/*.fas src/*.fasl`.
2. Run the suite on SBCL (primary): `sbcl --non-interactive --load tests/run.lisp`.
   ECL and CCL are also green: `ecl --load tests/run.lisp`,
   `ccl64 --load tests/run.lisp`. ABCL is broken at construction
   (`abcl --load tests/run.lisp`).
3. Get a compact summary by piping through the parser:
   `sbcl --non-interactive --load tests/run.lisp 2>&1 | python3
   tests/fiveam-progress.py` (add `--ci` / a file arg for CI).
4. A non-zero exit, a `COMPILE-FILE-ERROR`, or any `errored assertions: N`
   (N>0) means the build or a section is broken; the message names the
   offending file/form.
5. Report pass/fail/errored counts from the parser output.
6. If you edited a `src/*.lisp` and the change seems ignored, delete the stale
   `src/*.fas` / `src/*.fasl` and re-run.

## Skill: load in a REPL

1. `(ql:quickload :cl-dataframe)` — compiles and loads the system.
2. `(in-package :cl-dataframe)` or use the `#:cdf` / `#:cl-dataframe` prefix.
3. Exercise the demo: load `examples/demo.lisp` then `(cl-dataframe::df-demo)`
   (it is not exported), or run `make -C examples demo`.

## Skill: diagnose a failing test in isolation

Use this **before** editing source when a test is red or the cause is unclear.

1. Write a small `/tmp/diagNN.lisp` that:
   - loads the system: `(ql:quickload :cl-dataframe/tests :silent t :end t)`,
   - reproduces the failing call,
   - prints the offending value / form / macroexpansion / `(type-of …)` to
     `*error-output*`,
   - finishes with `(uiop:quit 0)`.
2. Run it: `sbcl --non-interactive --load /tmp/diagNN.lisp`.
3. Read the output to pin the **single root cause** (a wrong return type, an
   unbalanced form, a specifier-vs-symbol mismatch, an unnormalized name, …).
4. Apply the **minimal** fix to source (via *propose a change*), then run the
   **full suite** to confirm the fix and no regression.
5. If the cause is test-side (a typo / wrong expected value), note it for the
   user rather than editing the test unless asked.

## Skill: verify a macro expansion

When a `defmacro` (e.g. `should-error`) is involved, the **expansion** is what
runs — verify it.

1. Expand it: `(macroexpand-1 '(your-call …))` inside the relevant package,
   printing the result.
2. Check the splice: watch for the **backquote double-quote** gotcha
   (`` `(quote ,x) `` → `''X`, a list that `typep` rejects). For a bare type
   symbol in a `typep`/class position, build it via `list`/data-splice or
   evaluate an inner backquote as a whole before splicing.
3. Remember **macro args are raw** (unevaluated): a `'sym` arg arrives as the
   2-list `(quote sym)`; normalize with `cadr` / a `consp`+`eq` check.
4. Only after the expansion looks right, run the full suite.

## Skill: add a new verb (operation on a data frame)

1. Decide the contract: does it return a **new** frame (default, immutable) or
   mutate? Match the surrounding verbs; `cbind` is copy-on-modify (it builds a
   fresh frame and never `setf`s the input) — this is verified by the `cbind`
   test.
2. Implement it in `src/verbs.lisp`, reusing existing helpers:
   - row subsetting → `df-subset-rows` / `df-copy-column`
   - add/replace a column → `df-with-column` / `column-from-producer`
   - remove columns → `df-without-columns`
   - per-column map → `mapcar` over `(df-columns df)`
   - names: accept a STRING only (D-NAMING — symbols error), normalise with
     `coerce-name`, and compare names with `:test 'equal`
   - **Always wrap a returned row list in `df-subset-rows`** so the function
     returns a data frame, not raw indices (the `filter` bug).
3. **Never** read `col-data` directly when NAs are possible; use `col-ref` /
   `col-null-p` and carry the NA mask (see `df-copy-column`,
   `concatenate-columns`).
4. Build structs with the **no-arg constructor + `setf` on `slot-value`**
   pattern (`%make-*` helpers); do not use keyword initargs.
5. Keep it `loop`-free / `while`-free and standard-CL only (see portability
   caveats); never name a variable `t`/`nil`.
6. Export it in `src/package.lisp` (`:export`), with a one-line docstring.
7. Add a FiveAM test in `tests/dataframe-tests.lisp` using `iris-frame`.
8. Run **Skill: build & test**.

## Skill: add a new type spec

1. Add the keyword to `*all-types*` in `src/types.lisp`.
2. Add its array element type to `*type-element-types*`.
3. Add the reverse entry to `*element-type-to-spec*` (for inference).
4. If it needs per-value coercion, add a case to `coerce-value`. It dispatches
   on the type **name** via `cond`/`eq` (NOT `etypecase` — that dispatches on
   the runtime type of the specifier); put specific element types **before** the
   `t` catch-all.
5. If it should be recognized as numeric, add it to `numeric-p-type`.
6. Add type-inference and coercion tests; run **Skill: build & test**.

## Skill: add a new column field or struct

1. Because `defstruct` slot options are **not** portable here, add the slot to
   the plain `defstruct` and hand-write accessors with `slot-value` / `setf`
   (mirror the pattern in `column.lisp` / `dataframe.lisp`).
2. Build it with a no-arg `%make-*` constructor; propagate the new field through
   every place that constructs the struct (search for the `%make-*` call — e.g.
   `df-copy-column`, `concatenate-columns`, `rename`, `cbind`).
3. Export any new public accessors in `src/package.lisp`; add tests.

## Skill: add a test

1. Open `tests/dataframe-tests.lisp`; build frames with `iris-frame` (NAME/GROUP/HEIGHT)
   or `from-list-of-lists`.
2. Use `(is (equal EXPECTED ACTUAL))` for values (the FiveAM `is` signature is
   `(defmacro is (test &rest reason-args))`) and `(should-error FORM
   'condition)` for error paths. `should-error` is a **local macro** defined in
   this file (FiveAM 20241012-git does not provide it).
3. Multiple `(is …)` / `(should-error …)` calls in one `test` are fine.
4. Name tests `area/behavior` (e.g. `"aggregate/sum"`) and put them under the
   right `;;; ---` section.
5. Run **Skill: build & test**.

## Skill: clean up build artifacts

1. `git status --short` should show **no** `src/*.fas` / `src/*.fasl` — a
   `.gitignore` already excludes them.
2. To force a clean recompile: `rm -f src/*.fas src/*.fasl`, then re-run the
   build.

## Skill: change the printed form

1. Edit `src/print.lisp` only. Keep the conventions: NA renders as the literal
   string `"NA"`, headers are `"NAME (TYPE)"`, truncation shows
   `"... N more row(s)"`.
2. `defmethod print-object` for `data-frame` and `grouping` live here; keep
   `*print-pretty*` disabled during the frame print.
3. Verify visually with `(print-data-frame df :n 10)` from a REPL.
