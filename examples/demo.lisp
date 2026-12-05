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

    ;; Group the frame by its :group column and, for each group, report the
    ;; member count and the mean of :age and the derived :bmi column. group-by
    ;; is the working half of the group-by/aggregate story: it partitions the
    ;; rows by key; per-group summaries are computed here with the exported
    ;; column primitives (the aggregate verb itself is still gated behind
    ;; +NIL until Epic C lands).
    (format t "~&-- group-by :group (rows, mean age, mean BMI) --~%")
    (let* ((g (group-by with-bmi :group))
           ;; Sort groups by key for a stable, readable tour.
           (groups
            (sort (copy-list (grouping-groups g))
                  #'(lambda (a b)
                      (< (first (car a)) (first (car b)))))))
      (dolist (pair groups)
        (let* ((key (first (car pair)))  ; the group's :group value
               (idxs (cdr pair))          ; row indices in this group
               (ages (mapcar #'(lambda (i)
                                 (col-ref (df-column with-bmi :age) i))
                             idxs))
               (bmis (mapcar #'(lambda (i)
                                 (col-ref (df-column with-bmi :bmi) i))
                             idxs)))
          (format t "group ~A: ~A people, mean age ~,2F, mean BMI ~,2F~%"
                  key
                  (length idxs)
                  (/ (reduce #'+ ages :initial-value 0.0d0) (length idxs))
                  (/ (reduce #'+ bmis :initial-value 0.0d0) (length idxs))))))

    ;; (format t "~&-- aggregate mean age & height by group --~%")
    ;; (print-data-frame (aggregate with-bmi :group
    ;;                              :fun (let ((h (make-hash-table :test 'equal)))
    ;;                                     (setf (gethash :age h) :mean)
    ;;                                     (setf (gethash :height h) :mean)
    ;;                                     h)))
    with-bmi))
