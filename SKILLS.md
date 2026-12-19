# SKILLS.md

Reusable, step-by-step recipes for common tasks in **cl-dataframe**. Read
`AGENTS.md` first for conventions, portability caveats, the current build
status, the working rules, and the common gotchas. Each skill below is a
checklist, not prose.

>> **Current status:** the suite compiles and runs on **all four
> implementations — SBCL, ECL, CCL and ABCL — 200/200 passing, 0 FAILED,
> 0 ERRORED** (green; version 0.3.0). Epic A is landed through A.5
> (`coerce-name` + `:test 'equal`, deterministic `group-by` ordering,
> 0-based positional access in `df-column`/`df-column-p`); Epic C is landed
> (`aggregate` live, 5 tests); Epic D is landed (`defstruct` → `defclass`,
> which fixed ABCL — see `ABCL.md`); Epic F is landed (13 verbs →
> `defgeneric`/`defmethod`, `:reader`/`:accessor`/`:initarg` slot options,
> keyword-initarg `make-instance` — the CLOS public API is in place).
> D-NAMING is landed (strings-only names, `df-row` rename). Since the
> 152/152 baseline, the reviewed change sets landed with regression tests:
> `17de4d0` (error-report + print-object), `c620b43` (`col-set!` NA-model
> reconciliation), `c057823` (`rbind` target validation), `2298f71` (lossless
> NA export + `:na-mask` reconstruction; see ROADMAP M5 and `df-na-demo`).
> `string-to-symbol` is fully removed from `src/`. Open epics (proposed,
> see `ROADMAP.md`): Epic G (I/O), Epic H (views), Epic I (dictionary
> encoding), Epic J (joins), Epic K (sort/distinct/count), Epic N (statistical
> metadata), Epic M (chunked storage). Epics B (row labels) and Epic E
> (numeric arrays) are parked. See *Current state* / *Build & test status*
> in `AGENTS.md`.

---

## Working style with the user

Two points govern how you work with the user in this project:

- **Ask questions when you are not sure.** The user likes to help make
  decisions. When a choice is ambiguous — design, scope, trade-offs, a
  convention, or anything with more than one defensible answer — present the
  options with a recommendation and ask before implementing. Do not silently
  pick a design and proceed; surface the decision instead. Resolving open
  ROADMAP items (e.g. Epic F's F1–F8) is exactly the kind of question to put
  to the user, not to answer unilaterally.
- **Provide long, technical answers.** Do not worry about length. Explain
  what you did, why, and the reasoning behind it — trade-offs, file/line
  references, and the relevant code paths — in enough detail that the user
  can verify and learn from the explanation. Terseness is not a virtue here.

---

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
   `charp`/`single-float-p`, `defstruct` (fully removed — the four classes
   are `defclass`es), or `t`/`nil` bindings. **Note:** the `make-instance` keyword-initargs rule is stale
   relative to the Epic F spike — `:initarg` + keyword initargs are verified
   on SBCL/ECL/CCL/ABCL (the suite is 200/200 on all four). The tool may still
   flag `make-instance` with keyword initargs; that is a false positive —
   confirm with the suite before "fixing" it. On-demand:
   use the `cl_lint_package` tool on a file or the whole `src` tree
   before committing.
3. **cl-test-matrix** — multi-implementation test runner. Use the
   `cl_test_matrix` tool instead of hand-running the four interpreters:
   it purges stale `*.fas`/`*.fasl`, runs `tests/run.lisp` on
   SBCL/ECL/CCL/ABCL, pipes through `tests/fiveam-progress.py`, and
   reports PASS/FAIL/SKIP/TIMEOUT per implementation. Expected today:
   SBCL/ECL/CCL/ABCL PASS (200/200).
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
   ECL, CCL and ABCL are also green: `ecl --load tests/run.lisp`,
   `ccl64 --load tests/run.lisp`, `abcl --load tests/run.lisp`.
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
4. Apply the **minimal** fix to source, then run the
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
4. Build instances with `make-instance` and keyword initargs (e.g.
   `(make-instance 'column :name name :type spec :data vec :na-mask mask)`).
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

## Skill: add a new column field or class

1. Add the slot to the `defclass` with `:reader`/`:accessor`/`:initarg` slot
   options (verified on SBCL/ECL/CCL/ABCL) — e.g.
   `(name :accessor col-name :initarg :name)`. The generated accessors are
   the public API; keep the important docstrings (e.g. the `col-data` NA-mask
   warning) as comments, because auto-generated accessors carry no docstring.
2. Construct the instance with `make-instance` and keyword initargs
   (e.g. `(make-instance 'column :name name :type spec :data vec :na-mask mask)`);
   propagate the new field through every place that constructs the instance
   (search for `make-instance` — e.g. `df-copy-column`, `concatenate-columns`,
   `rename-columns`, `cbind`).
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
