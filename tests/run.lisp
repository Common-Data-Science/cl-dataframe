;;;; tests/run.lisp - run the test suite; exit status 0 when all pass.
;;;;
;;;; Works the same with both ways of running Lisp used here:
;;;;   sbcl --non-interactive --load tests/run.lisp     (SBCL + ~/quicklisp)
;;;;   ros run --load tests/run.lisp                    (Roswell)

(unless (find-package :ql)
  (load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname))))

;; Any error ends the run with a failure status instead of waiting in the
;; debugger (Roswell does not disable the debugger for --load).
(setf *debugger-hook*
      (lambda (condition hook)
        (declare (ignore hook))
        (format *error-output* "~&Error: ~a~%" condition)
        (uiop:quit 2)))

;; Find cl-dataframe.asd in this checkout, whatever the current directory.
(push (uiop:pathname-parent-directory-pathname
       (uiop:pathname-directory-pathname *load-truename*))
      asdf:*central-registry*)

(ql:quickload :cl-dataframe/tests :silent t)

(uiop:quit
 (if (uiop:symbol-call :cl-dataframe/tests :run-all)
     0
     1))
