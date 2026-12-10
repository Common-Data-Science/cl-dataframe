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
;;;   NAME      - the column's name (a string; normalised via COERCE-NAME).
;;;   TYPE      - a type-spec keyword (see types.lisp).
;;;   DATA      - the underlying typed vector; (length DATA) is the column
;;;               length.
;;;   NA-MASK   - NIL, or a bit vector the same length as DATA in which a 1
;;;               marks an NA position.
;;; :constructor nil suppresses the auto-generated MAKE-COLUMN constructor, which
;;; would otherwise collide with the hand-written (defun make-column ...) below.
;;; (ECL crashes at image init on that collision: "Not a valid function name".)
;;; We never call the generated constructor: instances are built with
;;; (make-instance 'column) plus setf on slot-value (see %make-column).
(defstruct column
  (:constructor nil)
  (name nil)
  (type :object)
  (data #())
  (na-mask nil))

;;; Accessors (hand-written, since :accessor is not portable here).
(defun col-name (c)  (slot-value c 'name))
(defun (setf col-name) (v c) (setf (slot-value c 'name) v))
(defun col-type (c)  (slot-value c 'type))
(defun col-data (c)
  "Return the raw data vector of COL. WARNING: this bypasses the NA mask —
positions marked NA still hold the type's filler (or a stale value after
col-set!), so reading col-data directly can observe values that are not
the column's logical contents. When NAs may be present, go through
col-ref / col-null-p instead; the only NA-free use is col-data on a
column whose NA mask is NIL."
  (slot-value c 'data))
(defun col-na-mask (c) (slot-value c 'na-mask))
(defun (setf col-na-mask) (v c) (setf (slot-value c 'na-mask) v))

;;; --------------------------------------------------------------------------
;;; Name normalisation
;;;
;;; Public verbs accept a column name as a STRING only. Per D-NAMING
;;; (ROADMAP), the pre-1.0 lenient symbol coercion has been removed: no
;;; backwards compatibility is required until 1.0.0. COERCE-NAME is the one
;;; place that reduces a name to the canonical form used internally: a string
;;; is used as-is (idempotent, so it may be called unconditionally); anything
;;; else — symbol, keyword, number — is an error. Names are compared
;;; CASE-SENSITIVELY (:test 'equal).

(defun coerce-name (name)
  "Normalise a column/frame NAME to a string: a string is returned unchanged
(idempotent); anything else errors. Per D-NAMING the API is strings-only —
symbols are no longer coerced (a pre-1.0.0 breaking change; no backwards
compatibility is required until 1.0.0). Names are compared case-sensitively
(:test 'equal)."
  (if (stringp name)
      name
      (error "Invalid column name ~S: names are strings (D-NAMING)"
             name)))

;;; --------------------------------------------------------------------------
;;; Construction
;;;

;; This build rejects keyword initargs on structure instances and does not
;; accept defstruct slot options, so we build each struct with a no-arg
;; make-instance followed by setf on slot-value.

(defun %column-initial-element (element-type)
  "Return a value legal as an element of a vector of ELEMENT-TYPE. Used only
to fill a freshly allocated vector before the real values are written in; it
must satisfy the element type, not match any data."
  (cond
    ((eq element-type 't)             nil)    ; object: NIL is any object
    ((consp element-type)            nil)    ; (member ...) lists: NIL is a member
    ((eq element-type 'character)    #\Space) ; char vectors cannot hold NIL
    ((eq element-type 'string)       "")
    ((eq element-type 'single-float) 0.0s0)
    ((eq element-type 'double-float) 0.0d0)
    (t 0)))

(defun %make-column (name type data &optional na-mask)
  "Build a COLUMN with the given NAME, TYPE, DATA vector, and optional
NA-MASK. No-arg make-instance plus setf on slot-value, as above."
  (let ((col (make-instance 'column)))
    (setf (slot-value col 'name) name
          (slot-value col 'type) type
          (slot-value col 'data) data
          (slot-value col 'na-mask) na-mask)
    col))

(defun %mask-na-p (mask i)
  "Return true when position I of the NA-MASK sequence MASK marks an NA: a
non-zero number (the internal byte-vector convention) or a non-nil value
(a boolean list/vector)."
  (let ((v (aref mask i)))
    (if (numberp v) (plusp v) v)))

(defun make-column (name data &key (type nil type-p) (na-mark *na*) na-mask)
  "Build a COLUMN named NAME from a sequence DATA. When TYPE is not given
the element type is inferred from the non-missing values of DATA. Entries
equal to NA-MARK, or NIL in a non-:object column, become NA positions.
When NA-MASK is given — a sequence the same length as DATA, non-zero (or
non-nil) at NA positions — it ALONE decides which positions are NA and the
marker/NIL detection is skipped: this is the reconstruction path for the
(VECTOR . NA-MASK) pairs AS-LIST-OF-LISTS returns, where the vector holds
the type's filler at NA slots (a NIL there is a legal :object value, not
an NA). A mask whose length disagrees with DATA is an error. NAME is
normalised to a string."
  (let* ((name (coerce-name name))
         (n (length data))
         (src (coerce data 'vector))
         (mask-in (if na-mask (coerce na-mask 'vector) nil)))
    (when (and mask-in (/= (length mask-in) n))
      (error "NA mask has length ~A; data has length ~A"
             (length mask-in) n))
    (let* ((spec (if type-p
                     (if (type-specp type)
                         type
                         (error "Unknown type specification: ~A" type))
                     ;; Infer from the non-missing values only: NA entries
                     ;; are markers, not data, and must not widen the
                     ;; inferred type. With NA-MASK the masked positions
                     ;; are the missing ones.
                     (if mask-in
                         (infer-type
                          (let ((out nil))
                            (dotimes (i n)
                              (unless (%mask-na-p mask-in i)
                                (push (aref src i) out)))
                            (nreverse out)))
                         (infer-type
                          (remove-if #'(lambda (x)
                                         (or (null x) (eql x na-mark)))
                                     (if (vectorp data) (coerce data 'list) data)))))))
      (let* ((etype (type-element-type spec))
             (vec (make-array n :element-type etype
                              :initial-element (%column-initial-element etype)))
             (mask (make-array n :element-type '(unsigned-byte 8)
                               :initial-element 0)))
        (dotimes (i n)
          (let ((x (aref src i)))
            (cond
              (mask-in
               ;; NA-MASK decides: masked positions are NA, everything
               ;; else is a present value (coerced to the element type).
               (if (%mask-na-p mask-in i)
                   (setf (aref mask i) 1)
                   (setf (aref vec i)
                         (coerce-value x etype))))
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
          (%make-column name spec vec (if any-na mask nil)))))))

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
  "Set the I-th value of COL to VAL, coercing it to the column's type. A NIL
value is an NA in a non-:object column (matching make-column, where NIL is
ruled out by the type), while in an :object column NIL is a legitimate value
and is stored as-is. The NA marker *na* sets the position to NA in every
column type (again matching make-column). When a position is set to NA, the
underlying data slot is reset to the type's legal filler value, so col-data
cannot leak a stale value."
  (let* ((etype (type-element-type (col-type col)))
         (na-p (or (eql val *na*)
                   (and (null val)
                        (not (eq (col-type col) :object))))))
    (if na-p
        (let ((mask (or (col-na-mask col)
                        (setf (col-na-mask col)
                              (make-array (col-length col)
                                        :element-type '(unsigned-byte 8)
                                        :initial-element 0)))))
          (setf (aref mask i) 1
                (aref (col-data col) i)
                (%column-initial-element etype))
          nil)
        (setf (aref (col-data col) i)
              (coerce-value val etype)))))

(defsetf col-ref (col i) (val)
  "Set the I-th value of COL to VAL. See COL-SET!."
  `(col-set! ,col ,i ,val))
