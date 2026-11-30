;;;; tests/run.lisp - run the test suite; exit status 0 when all pass.
;;;;
;;;; Run it the way this project uses it:
;;;;   sbcl --non-interactive --load tests/run.lisp     (SBCL + ~/quicklisp)

(unless (find-package :ql)
  (load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname))))

;; Any error ends the run with a failure status instead of waiting in the
;; debugger (SBCL's --non-interactive does not stop in the debugger on error).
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
