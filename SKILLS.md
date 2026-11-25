# SKILLS.md

Reusable, step-by-step recipes for common tasks in **cl-dataframe**. Read
`AGENTS.md` first for conventions, portability caveats, and the current build
status. Each skill below is a checklist, not prose.

> **Prerequisite for every skill that needs a build:** the suite currently does
> not compile (`src/verbs.lisp` binds `t` in a lambda list — see *Known issue*
> in `AGENTS.md`). Fix that first if you need a green build.

---

## Skill: build & test

1. Run the suite and read the exit status:
   - SBCL: `sbcl --non-interactive --load tests/run.lisp`
   - ECL: `ecl --eval '(load (merge-pathnames "quicklisp/setup.lisp"
     (user-homedir-pathname)))' --eval '(ql:quickload :cl-dataframe/tests
     :silent t)' --eval '(if (cl-dataframe/tests:run-all) (uiop:quit 0)
     (uiop:quit 1))'`
2. A non-zero exit or a `COMPILE-FILE-ERROR` / caught `ERROR` means the build is
   broken; the message names the offending file and form.
3. If you edited a `src/*.lisp` and the change seems ignored, delete the stale
   `src/*.fas` and `src/*.fasl` and re-run.
4. Report pass/fail counts from FiveAM's `explain!` output.

## Skill: load in a REPL

1. `(ql:quickload :cl-dataframe)` — compiles and loads the system.
2. `(in-package :cl-dataframe)` or use the `#:cdf` / `#:cl-dataframe` prefix.
3. Exercise the demo: load `examples/demo.lisp` then `(df-demo)`.

## Skill: add a new verb (operation on a data frame)

1. Decide the contract: does it return a **new** frame (default, immutable) or
   mutate? Match the surrounding verbs; `cbind` is the documented exception.
2. Implement it in `src/verbs.lisp`, reusing existing helpers:
   - row subsetting → `df-subset-rows` / `df-copy-column`
   - add/replace a column → `df-with-column` / `column-from-producer`
   - remove columns → `df-without-columns`
   - per-column map → `mapcar` over `(df-columns df)`
   - names: accept symbol-or-string, convert with `string-to-symbol`.
3. **Never** read `col-data` directly when NAs are possible; use `col-ref` /
   `col-null-p` and carry the NA mask (see `df-copy-column`, `concatenate-columns`).
4. Keep it `loop`-free and standard-CL only (see portability caveats).
5. Export it in `src/package.lisp` (`:export`), with a one-line docstring.
6. Add a FiveAM test in `tests/dataframe-tests.lisp` using `iris-frame`.
7. Run **Skill: build & test**.

## Skill: add a new type spec

1. Add the keyword to `*all-types*` in `src/types.lisp`.
2. Add its array element type to `*type-element-types*`.
3. Add the reverse entry to `*element-type-to-spec*` (for inference).
4. If it needs per-value coercion, add a case to `coerce-value` (put specific
   element types **before** the `t` catch-all in the `etypecase`).
5. If it should be recognized as numeric, add it to `numeric-p-type`.
6. Add type-inference and coercion tests; run **Skill: build & test**.

## Skill: add a new column field or struct

1. Because `defstruct` slot options are **not** portable here, add the slot to
   the plain `defstruct` and hand-write accessors with `slot-value` / `setf`
   (mirror the pattern in `column.lisp` / `dataframe.lisp`).
2. Propagate the new field through every place that constructs the struct
   (search for `make-instance 'column` / `make-instance 'data-frame` — e.g.
   `df-copy-column`, `concatenate-columns`, `rename`, `aggregate`, `cbind`).
3. Export any new public accessors in `src/package.lisp`; add tests.

## Skill: add a test

1. Open `tests/dataframe-tests.lisp`; build frames with `iris-frame` (NAME/GROUP/HEIGHT)
   or `from-list-of-lists`.
2. Use `(is EXPECTED ACTUAL)` for values and `(should-error FORM
   'condition)` for error paths.
3. Name tests `area/behavior` (e.g. `"aggregate/sum"`) and put them under the
   right `;;; ---` section.
4. Run **Skill: build & test**.

## Skill: fix the build blocker (`t` in `rbind`)

1. In `src/verbs.lisp`, find the `rbind` mapcar that does
   `(mapcar #'(lambda (t) …) more)` — `t` is a constant and is illegal as a
   lambda parameter.
2. Rename the parameter (e.g. to `more` or `target`) and update its uses inside
   the lambda.
3. Recompile and run **Skill: build & test**.

## Skill: clean up build artifacts

1. `git status --short` shows `?? src/*.fas` / `?? src/*.fasl` — compiled
   output, never commit it.
2. Create a `.gitignore` with `*.fas` and `*.fasl` before committing.
3. To force a clean recompile: `rm -f src/*.fas src/*.fasl`, then re-run the
   build.

## Skill: change the printed form

1. Edit `src/print.lisp` only. Keep the conventions: NA renders as the literal
   string `"NA"`, headers are `"NAME (TYPE)"`, truncation shows
   `"... N more row(s)"`.
2. `defmethod print-object` for `data-frame` and `grouping` live here; keep
   `*print-pretty*` disabled during the frame print.
3. Verify visually with `(print-data-frame df :n 10)` from a REPL.
