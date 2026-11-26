# examples/Makefile -- build cl-dataframe and run the demo tour, then exit.
#
#   make demo      (default)  build cl-dataframe and run examples/demo.lisp
#
# Output is left verbose. run.lisp locates cl-dataframe.asd relative to itself,
# so this target works from any working directory. It ends with a non-zero status
# if the build or the demo errors, so make reports the failure instead of hiding
# it.

.PHONY: demo

demo:
	sbcl --non-interactive --load run.lisp
