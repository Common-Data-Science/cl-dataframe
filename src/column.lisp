;;;; src/column.lisp
;;;;
;;;; A COLUMN is a named, typed, fixed-length column of a data frame: an
;;;; ordered typed vector of values plus, optionally, a NA mask (a bit
;;;; vector, R-style). The column is the unit that a data frame is a list
;;;; of.
;;;;
;;;; NOTE ON PORTABILITY: the slot options (:accessor, :type, :initform, ...)
;;;; of DEFSTRUCT are not accepted by every implementation (notably the
;;;; MacPorts ECL/SBCL builds in this environment), so we use a plain
;;;; DEFSTRUCT and define accessors by hand with SLOT-VALUE / SETF.

(in-package #:cl-dataframe)

;;; A missing-value marker, distinct from NIL (which may itself be a value in
;;; an :object column).
(defparameter *na* (list '%na%)
  "The marker for a missing value when materialising columns. A NIL in a
non-:object column is also treated as NA, matching R's behaviour where the
type already rules out NIL.")

;;; Column storage.
;;;
;;;   NAME      - the column's name (a symbol or string).
;;;   TYPE      - a type-spec keyword (see types.lisp).
;;;   DATA      - the underlying typed vector; (length DATA) is the column
;;;               length.
;;;   NA-MASK   - NIL, or a bit vector the same length as DATA in which a 1
;;;               marks an NA position.
(defstruct column
  (name nil)
  (type :object)
  (data #())
  (na-mask nil))

;;; Accessors (hand-written, since :accessor is not portable here).
(defun col-name (c)  (slot-value c 'name))
(defun (setf col-name) (v c) (setf (slot-value c 'name) v))
(defun col-type (c)  (slot-value c 'type))
(defun col-data (c)  (slot-value c 'data))
(defun col-na-mask (c) (slot-value c 'na-mask))
(defun (setf col-na-mask) (v c) (setf (slot-value c 'na-mask) v))

;;; --------------------------------------------------------------------------
;;; Construction
;;;

(defun make-column (name data &key (type nil type-p) (na-mark *na*))
  "Build a COLUMN named NAME from a sequence DATA. When TYPE is not given
the element type is inferred from DATA. Entries equal to NA-MARK, or NIL in a
non-:object column, become NA positions."
  (let ((spec (if type-p
                  (if (type-specp type)
                      type
                      (error "Unknown type specification: ~A" type))
                  (infer-type data))))
    (let* ((n (length data))
           (etype (type-element-type spec))
           (vec (make-array n :element-type etype
                            :initial-element (if (or (eq etype 't)
                                                    (eq etype 'character))
                                                 nil
                                                 0)))
           (mask (make-array n :element-type '(unsigned-byte 8)
                             :initial-element 0))
           (src (coerce data 'vector)))
      (dotimes (i n)
        (let ((x (aref src i)))
          (cond
            ((eql x na-mark)
             (setf (aref mask i) 1))
            ((and (null x) (not (eq etype 't)))
             ;; NIL is an NA in a non-object column.
             (setf (aref mask i) 1))
            (t
             (setf (aref vec i)
                   (coerce-value x etype))))))
      ;; A column with no NAs does not need a mask at all.
      (let ((any-na (find 1 mask)))
        (make-instance 'column
                      :name name
                      :type spec
                      :data vec
                      :na-mask (if any-na mask nil))))))

(defun col-length (col)
  "Return the number of rows in COL."
  (length (col-data col)))

(defun col-null-p (col i)
  "Return true when the I-th value of COL is NA."
  (and (col-na-mask col)
       (plusp (aref (col-na-mask col) i))))

(defun col-ref (col i)
  "Return the I-th value of COL, or NIL when that position is NA."
  (if (col-null-p col i)
      nil
      (aref (col-data col) i)))

(defun col-set! (col i val)
  "Set the I-th value of COL to VAL, coercing it to the column's type. A
NIL value (or NA-MARK) sets that position to NA for a non-:object column."
  (if (or (null val)
          (and (not (eq (col-type col) :object))
               (eql val *na*)))
      (let ((mask (or (col-na-mask col)
                      (setf (col-na-mask col)
                            (make-array (col-length col)
                                        :element-type '(unsigned-byte 8)
                                        :initial-element 0)))))
        (setf (aref mask i) 1)
        nil)
      (setf (aref (col-data col) i)
            (coerce-value val (type-element-type (col-type col))))))

(defsetf col-ref (col i) (val)
  "Set the I-th value of COL to VAL. See COL-SET!."
  `(col-set! ,col ,i ,val))
