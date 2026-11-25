;;;; cl-dataframe.asd
;;;;
;;;; A columnar, typed-vector data frame for Common Lisp, inspired by R data
;;;; frames: a data frame is an ordered list of equal-length typed columns
;;;; (vectors), each addressed by a name.

(defsystem "cl-dataframe"
  :version "0.1.0"
  :description
  "Columnar, typed-vector data frames for Common Lisp, in the spirit of R
data frames: an ordered list of equal-length typed columns, each with a
name, plus a small set of verb-style operations (select, filter, mutate,
group-by/aggregate, ...)."
  :author "cl-dataframe contributors"
  :license "MIT"
  :depends-on ()
  :serial t
  :components
  ((:module "src"
    :components
    ((:file "package")
     (:file "types")
     (:file "column")
     (:file "dataframe")
     (:file "verbs")
     (:file "print")))))

(defsystem "cl-dataframe/tests"
  :description "Test suite for cl-dataframe."
  :author "cl-dataframe contributors"
  :license "MIT"
  :depends-on ("cl-dataframe" "fiveam")
  :serial t
  :components
  ((:module "tests"
    :components
    ((:file "package")
     (:file "dataframe-tests"))))
  :perform (test-op (o s)
    (uiop:symbol-call :cl-dataframe/tests :run-all)))
