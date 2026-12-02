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

.PHONY: test-sbcl test-ecl test-ccl test-all

# Default target: run both, SBCL first, then ECL. (Trivial/imperfect: if SBCL
# fails, make stops before running ECL.)
test-all: test-sbcl test-ecl test-ccl

test-sbcl:
	sbcl --non-interactive --load run.lisp

test-ecl:
	ecl --load run.lisp

test-ccl:
	ccl64 --load run.lisp
