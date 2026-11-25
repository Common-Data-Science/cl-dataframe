;;;; src/print.lisp
;;;;
;;;; Human-readable, R-style tabular printing for data frames.
;;;; PORTABILITY: no LOOP macro; uses only standard sequence operations.

(in-package #:cl-dataframe)

(defun format-cell (col i)
  "Return a string for the I-th cell of COL, rendering NA as \"NA\"."
  (if (col-null-p col i)
      "NA"
      (let ((v (col-ref col i)))
        (etypecase v
          (string v)
          (character (string v))
          (t
           (if (floatp v)
               (format nil "~A" v)
               (princ-to-string v)))))))

(defun pad (s w)
  "Left-align S in a field of exactly W characters: pad with spaces on the
right, or truncate to the first W characters."
  (let ((r (make-string w :initial-element #\Space)))
    (replace r s :start1 0 :end1 (min w (length s)))
    r))

(defun cell-widths (col shown)
  "Return the maximum printed width of the first SHOWN cells of COL."
  (let ((w 0))
    (dotimes (i shown)
      (setf w (max w (length (format-cell col i)))))
    w))

(defun print-data-frame (df &optional (stream *standard-output*)
                          (n 5) &key (name-max nil name-max-p))
  "Print DF to STREAM, R-style: a header line of \"NAME (TYPE)\" columns, a
separator, and up to N rows. A trailing ellipsis marks truncated frames.
NAME-MAX, when a positive integer, limits the printed header column width."
  (let* ((cols (df-columns df))
         (rows (df-row-count df))
         (shown (min n rows))
         (hdrs
          (mapcar #'(lambda (col)
                     (format nil "~A (~A)"
                             (if name-max-p
                                 (subseq (symbol-name (col-name col))
                                         0 (min name-max
                                                (length (symbol-name (col-name col)))))
                                 (symbol-name (col-name col)))
                             (col-type col)))
                  cols))
         (widths
          (mapcar #'(lambda (col h)
                     (max (length h) (cell-widths col shown)))
                  cols hdrs)))
    (when (zerop rows)
      (format stream "<empty data frame: ~A columns>" (length cols)))
    (when rows
      ;; Header: "NAME (TYPE)" per column, one space between.
      (dolist (pair (mapcar #'cons hdrs widths))
        (format stream "~A " (pad (car pair) (cdr pair))))
      (format stream "~&")
      ;; Separator.
      (dolist (w widths)
        (format stream "~A " (make-string w :initial-element #\-)))
      (format stream "~&")
      ;; Body.
      (dotimes (i shown)
        (dolist (pair (mapcar #'cons cols widths))
          (format stream "~A " (pad (format-cell (car pair) i) (cdr pair))))
        (format stream "~&")))
    (when (> rows shown)
      (format stream "... ~A more row~:P~%" (- rows shown))))
  nil)

(defmethod print-object ((df data-frame) stream)
  (let ((*print-pretty* nil))
    (format stream "#<data-frame ~A x ~A: ~A>"
            (df-row-count df) (length (df-columns df))
            (mapcar #'symbol-name (df-names df)))
    (print-data-frame df stream)))

(defmethod print-object ((g grouping) stream)
  (format stream "#<grouping ~A groups over ~A>~%"
          (length (grouping-groups g)) (grouping-keys g)))
