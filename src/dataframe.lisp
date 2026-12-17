;;;; src/dataframe.lisp
;;;;
;;;; A DATA-FRAME is an ordered list of equal-length columns, each with a
;;;; unique name, in the manner of an R data frame. It is stored as a list
;;;; of COLUMNs; columns are looked up by name.

(in-package #:cl-dataframe)

(defclass data-frame ()
  ((columns)
   (names)))

;; A defclass generates no constructor, so the hand-written (defun
;; make-data-frame ...) cannot collide with one (the defstruct-era
;; (:constructor nil) workaround is no longer needed). Instances are built
;; with (make-instance 'data-frame) plus setf on slot-value.

;;; Accessors (hand-written; :accessor is not portable in this environment).
(defun df-columns (df) (slot-value df 'columns))
(defun (setf df-columns) (v df) (setf (slot-value df 'columns) v))
(defun df-names (df) (slot-value df 'names))
(defun (setf df-names) (v df) (setf (slot-value df 'names) v))

;;; Conditions -----------------------------------------------------------------

(define-condition column-length-mismatch (error)
  ((lengths :initarg :lengths :reader cmm-lengths)
   (column  :initarg :column  :reader cmm-column))
  (:report
   (lambda (c s)
     (format s "Column ~A has length ~A; data frame requires equal column lengths."
             (cmm-column c) (cmm-lengths c)))))

(define-condition unknown-column (error)
  ((column :initarg :column :reader ucc-column)
   (frame  :initarg :frame  :reader ucc-frame))
  (:report
   (lambda (c s)
     (format s "No such column: ~A. Available columns: ~{~A~^, ~}."
             (ucc-column c)
             (df-names (ucc-frame c))))))

(define-condition column-index-out-of-range (error)
  ((index :initarg :index :reader cior-index)
   (frame :initarg :frame :reader cior-frame))
  (:report
   (lambda (c s)
     (format s "Column index ~A is out of range; frame has ~A columns."
             (cior-index c)
             (length (df-columns (cior-frame c)))))))

;;; --------------------------------------------------------------------------
;;; Construction
;;;

(defun check-equal-lengths (columns)
  "Error (COLUMN-LENGTH-MISMATCH) unless every column in COLUMNS has the
same length."
  (let* ((first (car columns))
         (n (col-length first))
         (bad nil))
    (dolist (col columns)
      (unless (eql (col-length col) n)
        (push (cons (col-name col) (col-length col)) bad)))
    (when bad
      ;; BAD holds (NAME . LENGTH) conses in reverse order; the offending
      ;; column's name and length go to the condition slots separately, so
      ;; the report reads "Column B has length 2; ...".
      (let ((offender (car (last bad))))
        (error 'column-length-mismatch
               :lengths (cdr offender)
               :column (car offender))))))

;; The slots are kept plain (no defclass slot options); each instance is
;; built with a no-arg make-instance plus setf on slot-value (the %make-*
;; helpers), with hand-written accessors, for portability.

(defun %make-data-frame (columns &optional names)
  "Build a DATA-FRAME with the given COLUMNS and optional pre-computed
NAMES. No-arg make-instance plus setf on slot-value, as above."
  (let ((df (make-instance 'data-frame)))
    (setf (slot-value df 'columns) columns
          (slot-value df 'names) names)
    df))

(defun make-data-frame (columns &optional (names nil names-p))
  "Build a DATA-FRAME from a list of COLUMNs. When NAMES is given it must
have the same length as COLUMNS; otherwise the columns' own names are
used. Errors if columns disagree in length."
  (let ((names (if names-p
                   names
                   (mapcar #'col-name columns))))
    (unless (= (length names) (length columns))
      (error "Names list (length ~A) must match columns (length ~A)"
             (length names) (length columns)))
    (check-equal-lengths columns)
    ;; Normalise names to strings for lookup.
    (let ((norm-names (mapcar #'coerce-name names)))
      (unless (= (length (remove-duplicates norm-names :test 'equal))
                 (length norm-names))
        (error "Duplicate column names: ~{~A~^, ~}" norm-names))
      (%make-data-frame columns norm-names))))

;;; --------------------------------------------------------------------------
;;; Accessors
;;;

(defun df-names-as-list (df)
  "Return the column names of DF as a list of strings."
  (df-names df))

(defun df-column-p (df name)
  "Return the column of DF at NAME (a symbol, string, or 0-based integer
index), or NIL if absent. Names are compared case-sensitively."
  (cond ((integerp name)
         (and (>= name 0)
              (nth name (df-columns df))))
        (t
         (let* ((nm (coerce-name name))
                (idx (position nm (df-names df) :test 'equal)))
           (when idx
             (nth idx (df-columns df)))))))

(defun df-column (df name)
  "Return the column of DF at NAME (a symbol, string, or 0-based integer
index). Errors (UNKNOWN-COLUMN) if absent by name; (COLUMN-INDEX-OUT-OF-RANGE)
if the index is negative or out of range."
  (let ((col (df-column-p df name)))
    (if col
        col
        (if (integerp name)
            (error 'column-index-out-of-range :index name :frame df)
            (error 'unknown-column :column name :frame df)))))

(defun df-row-count (df)
  "Return the number of rows in DF, or 0 for an empty frame."
  (if (df-columns df)
      (col-length (car (df-columns df)))
      0))

(defun df-shape (df)
  "Return (ROWS COLS) for DF, R-style: a two-element list, as R's dim()
returns a two-element vector."
  (list (df-row-count df) (length (df-columns df))))

(defun df-row (df i &optional (columns nil columns-p))
  "Return the I-th row of DF as a list of values, in column order. With
COLUMNS, return only those named columns."
  (let ((cols (if columns-p
                  (mapcar #'(lambda (c) (df-column df c)) columns)
                  (df-columns df))))
    (mapcar #'(lambda (col) (col-ref col i)) cols)))

;;; --------------------------------------------------------------------------
;;; Constructors from other representations
;;;

(defun from-list-of-lists (data &optional (names nil names-p))
  "Build a DATA-FRAME from a list of columns (each a sequence of values).
When NAMES is omitted, columns are named COL1, COL2, ..."
  (let ((cols nil)
        (i 1))
    (dolist (col data)
      (push (make-column
             (if names-p
                 (or (nth (1- i) names)
                     (format nil "COL~A" i))
                 (format nil "COL~A" i))
             col)
            cols)
      (incf i))
    (make-data-frame (nreverse cols))))

(defun as-list-of-lists (df)
  "Return DF as a list of (VECTOR . NA-MASK) pairs, one per column. VECTOR
is a fresh vector of the column's element type with the NA positions filled
by the type's legal filler value; NA-MASK is NIL when the column has no NAs,
otherwise a byte vector (1 at NA positions), matching the column's own NA
mask convention. No information is lost: the pair records both the values
and the missingness exactly. The mask is a COPY, so the result never
aliases the input frame's internals."
  (mapcar (lambda (col)
            (let* ((n (col-length col))
                   (etype (type-element-type (col-type col)))
                   (vec (make-array n :element-type etype
                                    :initial-element (%column-initial-element etype)))
                   (mask (col-na-mask col)))
              (dotimes (i n)
                (unless (col-null-p col i)
                  (setf (aref vec i) (col-ref col i))))
              (cons vec (when mask (copy-seq mask)))))
          (df-columns df)))
