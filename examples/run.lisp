;;;; examples/run.lisp
;;;; Build cl-dataframe and run the demo tour, then exit.
;;;;
;;;;   sbcl --non-interactive --load run.lisp
;;;;   ecl  --load run.lisp

(unless (find-package :ql)
  (load (merge-pathnames "quicklisp/setup.lisp"
                         (user-homedir-pathname))))

;; Let ASDF find cl-dataframe.asd in the parent of this examples/ directory.
(push (uiop:pathname-parent-directory-pathname
        (uiop:pathname-directory-pathname *load-truename*))
      asdf:*central-registry*)

(ql:quickload :cl-dataframe :silent t)

;; Load the tour. demo.lisp does (in-package #:cl-dataframe) and defines df-demo
;; there without exporting it, so reach it with the internal (double-colon) name.
(load (merge-pathnames "demo.lisp"
                       (uiop:pathname-directory-pathname *load-truename*)))
(cl-dataframe::df-demo)
(uiop:quit 0)
