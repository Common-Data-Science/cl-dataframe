;;;; examples/demo.lisp
;;;;
;;;; A small tour of cl-dataframe. Load a Quicklisp environment and run:
;;;;   (ql:quickload :cl-dataframe)
;;;;   (load "examples/demo.lisp")
;;;;
;;;; or, in a REPL:
;;;;   (ql:quickload :cl-dataframe)
;;;;   (in-package :cl-dataframe)
;;;;   (df-demo)

(in-package #:cl-dataframe)

(defun df-demo ()
  "Build a tiny data frame and exercise the main verbs."
  (let* (;; A "people" frame.
         (people
          (from-list-of-lists
           (list '("alice" "bob" "carol" "dave" "erin")
                 '(1 1 2 2 3)
                 '(25 40 35 50 45)
                 '(1.70d0 1.80d0 1.60d0 1.75d0 1.55d0))
           '(:name :group :age :height)))
         ;; Add a derived column with a function of the row index.
         (with-bmi
          (mutate people
                  :bmi
                  #'(lambda (i)
                      (/ (col-ref (df-column people :age) i)
                         (expt (col-ref (df-column people :height) i) 2)))
                  :tall?
                  #'(lambda (i)
                      (> (col-ref (df-column people :height) i)
                         1.70d0)))))
    (format t "~&-- people --~%")
    (print-data-frame people *standard-output* 10)
    (format t "~&-- select + filter (tall, by name/height) --~%")
    (print-data-frame (select (filter with-bmi #'(lambda (r) (fourth r)))
                              :name :height))

    ;; (format t "~&-- aggregate mean age & height by group --~%")
    ;; (print-data-frame (aggregate with-bmi :group
    ;;                              :fun (let ((h (make-hash-table :test 'equal)))
    ;;                                     (setf (gethash :age h) :mean)
    ;;                                     (setf (gethash :height h) :mean)
    ;;                                     h)))
    with-bmi))
