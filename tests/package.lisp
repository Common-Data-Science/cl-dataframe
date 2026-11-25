;;;; tests/package.lisp

(defpackage #:cl-dataframe/tests
  (:use #:cl #:fiveam #:cl-dataframe)
  (:export #:run-all))

(in-package #:cl-dataframe/tests)

(def-suite :cl-dataframe
  :description "All cl-dataframe tests.")

(defun run-all ()
  "Run every test; print the report; return T when all passed."
  (let ((results (run :cl-dataframe)))
    (explain! results)
    (every (lambda (r) (typep r 'fiveam::test-passed)) results)))
