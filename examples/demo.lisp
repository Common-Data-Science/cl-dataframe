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
           '("NAME" "GROUP" "AGE" "HEIGHT")))
         ;; Add a derived column with a function of the row index.
         (with-bmi
          (mutate people
                  "BMI"
                  #'(lambda (i)
                      (/ (col-ref (df-column people "AGE") i)
                         (expt (col-ref (df-column people "HEIGHT") i) 2)))
                  "TALL?"
                  #'(lambda (i)
                      (> (col-ref (df-column people "HEIGHT") i)
                         1.70d0)))))
    (format t "~&-- people --~%")
    (print-data-frame people *standard-output* 10)
    (format t "~&-- select + filter (tall, by name/height) --~%")
    (print-data-frame (select (filter with-bmi #'(lambda (r) (fourth r)))
                              "NAME" "HEIGHT"))

    ;; Group the frame by its :group column and, for each group, report the
    ;; member count and the mean of :age and the derived :bmi column. group-by
    ;; partitions the rows by key; per-group summaries are computed here with
    ;; the exported column primitives (the aggregate verb is available — see
    ;; the commented example below).
    (format t "~&-- group-by "GROUP" (rows, mean age, mean BMI) --~%")
    (let* ((g (group-by with-bmi "GROUP"))
           ;; Sort groups by key for a stable, readable tour.
           (groups
            (sort (copy-list (grouping-groups g))
                  #'(lambda (a b)
                      (< (first (car a)) (first (car b)))))))
      (dolist (pair groups)
        (let* ((key (first (car pair)))  ; the group's "GROUP" value
               (idxs (cdr pair))          ; row indices in this group
               (ages (mapcar #'(lambda (i)
                                 (col-ref (df-column with-bmi "AGE") i))
                             idxs))
               (bmis (mapcar #'(lambda (i)
                                 (col-ref (df-column with-bmi "BMI") i))
                             idxs)))
          (format t "group ~A: ~A people, mean age ~,2F, mean BMI ~,2F~%"
                  key
                  (length idxs)
                  (/ (reduce #'+ ages :initial-value 0.0d0) (length idxs))
                  (/ (reduce #'+ bmis :initial-value 0.0d0) (length idxs))))))

    ;; (format t "~&-- aggregate mean age & height by group --~%")
    ;; (print-data-frame (aggregate with-bmi :group
    ;;                              :fun (let ((h (make-hash-table :test 'equal)))
    ;;                                     (setf (gethash "AGE" h) :mean)
    ;;                                     (setf (gethash "HEIGHT" h) :mean)
    ;;                                     h)))
    (df-na-demo)
    with-bmi))

(defun df-na-demo ()
  "Round-trip NAs through the export/reconstruction path. Exports a frame
with as-list-of-lists — each column becomes a (VECTOR . NA-MASK) pair —
detects the missing positions from the mask, then rebuilds the frame with
make-column :na-mask and shows the NAs survive."
  (let* ((scores
          (make-data-frame
           (list (make-column "name" (list "alice" "bob" "carol" "dave"))
                 ;; An NA in a fixnum column: *na* marks the missing slot.
                 (make-column "score" (list 10 *na* 30 40)))))
         (exported (as-list-of-lists scores))
         (score-pair (second exported))
         (score-vec (car score-pair))
         (score-mask (cdr score-pair)))
    (format t "~&-- scores (score has an NA at row 1) --~%")
    (print-data-frame scores *standard-output* 10)
    (format t "~&-- as-list-of-lists: each column is (vector . na-mask) --~%")
    (format t "score vector: ~A~%" (coerce score-vec 'list))
    (format t "score mask:   ~A  (1 = NA)~%" (coerce score-mask 'list))
    ;; Detect the missing positions from the mask itself.
    (let ((na-positions nil))
      (dotimes (i (length score-mask))
        (when (plusp (aref score-mask i))
          (push i na-positions)))
      (format t "NA positions detected from the mask: ~A~%"
              (nreverse na-positions)))
    ;; Reconstruct: make-column with :na-mask reads the pair back. The
    ;; vector's filler 0 at the NA slot is NOT data — the mask rules.
    (format t "~&-- reconstructed with make-column :na-mask --~%")
    (let ((rebuilt
           (make-data-frame
            (list (make-column "name" (car (first exported)))
                  (make-column "score" score-vec :na-mask score-mask)))))
      (print-data-frame rebuilt *standard-output* 10)
      rebuilt)))
