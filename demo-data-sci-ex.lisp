


;; AI junior programming: start by running ollama launch pi

;; to do data science, with slime, start the right compiler using: 
;;     C-u M-x slime   ccl/sbcl/abcl ....






;; file for manually working in SLIME to program

(ql:quickload :cl-dataframe)

(in-package :cl-user)
(use-package :cl-dataframe)

(defun iris-frame ()
  (from-list-of-lists
   (list '("a" "b" "c" "d" "e")
         '(1 1 2 2 3)
         '(10.0d0 20.0d0 30.0d0 40.0d0 50.0d0))
   '(:name :group :height)))


(let* ((df (iris-frame))
       (g (group-by df :group)))
  (length (grouping-groups g)))


(let* ((df (iris-frame))
       (g (group-by df :group)))
  (length (cdr (first (grouping-groups g)))))



(let* ((df (iris-frame))
       (g (group-by df :group)))
  (cdr (first (grouping-groups g))))

(let* ((df (iris-frame))
       (g (group-by df :group)))
  (first (grouping-groups g)))




