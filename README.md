# Dataframes for Common Data Science

A columnar, typed-vector data frame for Common Lisp, in the spirit of R data
frames: an ordered list of equal-length typed columns (vectors), each addressed
by a name, plus a small set of R-style verbs (`select`, `filter`, `mutate`,
`slice`, `rename-columns`, `rbind`/`cbind`, `group-by`/`aggregate`).

The point of a dataframe in Common Data Science is to "hold" the
dataset as given, along with metadata relevant to data matters such as
codes, data source, statistical properties, probabilistic properties,
and similar metadata which is useful for ensuring appropriate
application of data science tools and methods.  It is not intended to
be the source from which computations or displays "direct from source"
happen.  Rather, it has the actual numbers, knowledge of the
particular coding or data structure most appropriate to hold the
numbers (int, bigint, double, quad, fixnum, string, ... ) or coding
metadata (if coded 1 and 0 originally, what do they actually mean and
how were they obtained?), licenses and intended direct use and
corresponding legal basis for processing, owners, stewards, and
role-inhabitants along with contact information.

## Status

| | |
|---|---|
| Version | **0.3.0** |
| Test suite | **200/200** — 0 FAILED, 0 ERRORED |
| Implementations | SBCL, ECL, CCL, ABCL (all green) |
| Epics landed | A (strings-only names, 0-based positional access), C (`aggregate`), D (ABCL support), F (CLOS verbs) |
| Epics parked | B (row labels), E (numerical arrays) — parked by user decision |
| Epics open | G (I/O), H (views), I (dictionary encoding), J (joins), K (sort/distinct/count), N (statistical metadata), M (chunked storage) |

## Quickstart

Build and run the test suite (Quicklisp at `~/quicklisp`):

```sh
rm -f src/*.fas src/*.fasl        # clear stale output first
make -C tests test-sbcl           # or test-ecl / test-ccl / test-abcl / test-all
```

Or directly:

```sh
sbcl --non-interactive --load tests/run.lisp
```

Run the demo tour (SBCL, ECL, CCL):

```sh
make -C examples demo
```

## API tour

The 13 public verbs (all `defgeneric`s over the `data-frame` class):

`select` · `drop-columns` · `rename-columns` · `add-column` · `mutate` ·
`filter` · `slice` · `head` · `tail` · `rbind` · `cbind` · `group-by` ·
`aggregate`

Plus core accessors (`df-column`, `df-column-p`, `df-names`, `df-row`,
`df-row-count`, `df-shape`), constructors (`make-data-frame`,
`from-list-of-lists`), export (`as-list-of-lists`), and `print-data-frame`.

Names are **strings only** (D-NAMING): symbols error. Columns are reachable by
name or by 0-based index. See `AGENTS.md` for the full contract and
`ROADMAP.md` for design decisions and open epics.

## Extensibility (v0.3.0 and later, Epic F)

The 13 public verbs (`select`, `drop-columns`, `rename-columns`, `add-column`,
`mutate`, `filter`, `slice`, `head`, `tail`, `rbind`, `cbind`, `group-by`,
`aggregate`) are **generic functions** over the `data-frame` class. A user may
subclass `data-frame` and add methods on any of them — the extension point
the epic exists to provide:

```lisp
(defclass my-frame (data-frame) ())

(defmethod select ((df my-frame) &rest names)
  ;; custom dispatch for the subclass
  (make-data-frame (mapcar #'(lambda (nm) (df-column df nm)) names)))
```

The default methods are defined on the plain `data-frame` class; subclassing
does not require re-implementing the whole verb set — only the verbs you
want to customise. Public call syntax (`(select df "x")`) is unchanged, so
existing code keeps working. Internal helpers (`df-copy-column`,
`df-subset-rows`, `concatenate-columns`, `column-from-producer`,
`rbind-target-columns`) are plain functions and are not dispatch points.

## Project layout

```
src/                 package + types + column + data-frame + verbs + print
tests/               FiveAM suite (run.lisp + fiveam-progress.py parser)
examples/            demo tour (demo.lisp + run.lisp + Makefile)
ROADMAP.md           design decisions + open epics
AGENTS.md            conventions, build/test status, working rules
SKILLS.md            reusable step-by-step recipes
ABCL.md              ABCL spike findings + Epic D record
```

## Documentation

- `AGENTS.md` — conventions, portability caveats, current build & test status,
  working rules, common gotchas
- `ROADMAP.md` — locked decisions (D-SCOPE, D-NAMING, D-REPR), landed epics,
  open epics (G–N), parked epics (B, E)
- `SKILLS.md` — recipes for build/test, new verbs, new types, new tests
- `ABCL.md` — ABCL spike findings and the Epic D record
- `tests/fiveam-progress.md` — the FiveAM progress parser
- `examples/README.md` — how to run the demo

## Design/Implementation Team

supported with Qwen and Inkling-mini doing a local job as a junior dev programmer.  
Review by AJR.
