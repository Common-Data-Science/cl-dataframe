# tests/Makefile -- run the cl-dataframe FiveAM test suite.
#
#   make test-sbcl   run the suite under SBCL   (default reference; green)
#   make test-ecl    run the suite under ECL     (green)
#   make test-ccl    run the suite under CCL     (ccl64; 1 GROUP-BY failure)
#   make test-abcl   run the suite under ABCL    (broken at construction)
#   make test-all    run under SBCL, ECL, CCL, then ABCL  (default target)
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

# Default target: run SBCL, then ECL, then CCL, then ABCL. (Trivial/imperfect:
# make stops at the first failing target, so it "honestly fails" — CCL and ABCL
# currently fail, so test-all does not reach a clean exit.)
test-all: test-sbcl test-ecl test-ccl test-abcl

test-sbcl:
	sbcl --non-interactive --load run.lisp

test-ecl:
	ecl --load run.lisp

test-ccl:
	ccl64 --load run.lisp

test-abcl:
	abcl --load run.lisp
