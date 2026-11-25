# tests/Makefile -- run the cl-dataframe FiveAM test suite.
#
#   make test-sbcl   run the suite under SBCL
#   make test-ecl    run the suite under ECL
#   make test-all    run under SBCL, then ECL   (default target)
#
# Output is deliberately left fully verbose -- do not redirect it away. Pipe it to
# a file and summarize afterward, for example:
#
#     make test-all > run.log 2>&1
#
# run.lisp (in this directory) locates cl-dataframe.asd relative to its own path,
# so these targets work from any working directory. Each run ends with a non-zero
# status when any test fails, so make reports the failure instead of hiding it.
#
# NOTE: the ECL target is known not to build src/verbs.lisp yet (a tracked,
# separate ECL-only issue). It is left as-is for now.

.PHONY: test-sbcl test-ecl test-all

# Default target: run both, SBCL first, then ECL. (Trivial/imperfect: if SBCL
# fails, make stops before running ECL.)
test-all: test-sbcl test-ecl

test-sbcl:
	sbcl --non-interactive --load run.lisp

test-ecl:
	ecl --load run.lisp
