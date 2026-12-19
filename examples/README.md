# cl-dataframe demo

A short tour of the main verbs, run via the `Makefile` in this directory.

## Prerequisites

- A Lisp implementation — **SBCL**, **ECL** or **CCL** (the `make demo`
  target runs all three; ABCL is not wired into the demo Makefile).
- [Quicklisp](https://www.quicklisp.org/) set up for your Lisp
  (`~/quicklisp/setup.lisp` is detected automatically).

## Run it

From this `examples/` directory:

```sh
make demo
```

Or from anywhere in the project:

```sh
make -C examples demo
```

`make demo` builds `:cl-dataframe` and runs `examples/demo.lisp`, then exits.
It exits non-zero if the build or the demo errors, so a failed run is visible.

### Other implementations

The demo runner works with any Quicklisp-enabled Lisp. For ECL:

```sh
cd examples && ecl --load run.lisp
```

## What the demo does

`demo.lisp` defines `df-demo`, which builds a tiny "people" data frame and
exercises the core verbs:

- `from-list-of-lists` — build a frame from column lists,
- `mutate` — add derived columns (a BMI column and a `:tall?` flag),
- `filter` / `select` — pick rows and project columns,
- `print-data-frame` — print the result.

## Running it in a REPL

You can also drive it interactively:

```lisp
(ql:quickload :cl-dataframe)
(in-package :cl-dataframe)
(load "examples/demo.lisp")   ; relative to your current directory
(df-demo)
```
