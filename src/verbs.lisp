;;;; src/verbs.lisp
;;;;
;;;; R-style operations on data frames: select, filter, mutate, slice,
;;;; rename, drop, rbind/cbind, and group-by/aggregate. Each verb returns a
;;;; new data frame (frames are treated as immutable), except the few that
;;;; mutate a copy.
;;;;
;;;; PORTABILITY: this file avoids the LOOP macro (ECL's LOOP is limited and
;;;; its `when ... thereis` form is rejected), using only standard sequence
;;;; and list operations.

(in-package #:cl-dataframe)

;;; --------------------------------------------------------------------------
;;; Small helpers
;;;

(defun iota (n)
  "Return the list of integers 0..N-1."
  (let ((out nil))
    (dotimes (i n) (push i out))
    (nreverse out)))

(defun iota-from (a b)
  "Return the list of integers A..B-1 (ascending, empty when A >= B)."
  (let ((out nil))
    (dotimes (i (max 0 (- b a))) (push (+ a i) out))
    (nreverse out)))

(defun any-nonzero (seq)
  "Return true when some element of the sequence SEQ is non-zero."
  (find 1 seq))

(defun find-rename (pairs nm)
  "Given a flat (OLD NEW OLD NEW ...) list PAIRS, return the new name for NM
(a name), or NIL if NM is not renamed. OLD/NEW may be symbols or strings; names
are compared case-sensitively (:test 'equal)."
  (do ((p pairs (cddr p)))
      ((null p) nil)
    (let* ((old (coerce-name (car p)))
           (new (coerce-name (cadr p))))
      (when (string= nm old)
        (return new)))))

;;; --------------------------------------------------------------------------
;;; Internal helpers
;;;

(defun df-subset-rows (df indices)
  "Return a copy of DF containing the rows at the given row INDICES (a
sequence of non-negative integers, in order)."
  (make-data-frame
   (mapcar #'(lambda (col) (df-copy-column col indices))
           (df-columns df))))

(defun df-copy-column (col indices)
  "Return a copy of COL restricted to the rows in INDICES, preserving its
type and its NA mask."
  (let* ((n (length indices))
         (etype (type-element-type (col-type col)))
         (init (%column-initial-element etype))
         (vec (make-array n :element-type etype :initial-element init))
         (mask (make-array n :element-type '(unsigned-byte 8)
                           :initial-element 0))
         (idx (coerce indices 'list)))
    (dotimes (i n)
      (let ((src (elt idx i)))
        (if (col-null-p col src)
            (setf (aref mask i) 1)
            (setf (aref vec i) (col-ref col src)))))
    (%make-column (col-name col)
                  (col-type col)
                  vec
                  (if (any-nonzero mask) mask nil))))

(defun df-with-column (df col)
  "Return DF with COL appended as a new column (copy of the columns list)."
  (make-data-frame (append (df-columns df) (list col))))

(defun df-without-columns (df names)
  "Return DF with the named columns removed."
  (let ((str-names (mapcar #'coerce-name names)))
    (make-data-frame
     (remove-if #'(lambda (col)
                    (member (col-name col) str-names :test 'equal))
                (df-columns df)))))

;;; --------------------------------------------------------------------------
;;; Selection
;;;

(defgeneric select (df &rest names)
  (:documentation
   "Return a new frame containing only the named columns of DF, in the order
given. Names may be symbols or strings."))

(defmethod select ((df data-frame) &rest names)
  (make-data-frame (mapcar #'(lambda (nm) (df-column df nm)) names)))

(defgeneric drop-columns (df &rest names)
  (:documentation
   "Return a new frame with the named columns removed."))

(defmethod drop-columns ((df data-frame) &rest names)
  (df-without-columns df names))

(defgeneric rename-columns (df &rest pairs)
  (:documentation
   "Rename columns in DF. PAIRS is a flat list (OLD NEW OLD NEW ...); each OLD
and NEW may be a symbol or a string. Returns a new frame; the input frame and
its columns are not modified."))

(defmethod rename-columns ((df data-frame) &rest pairs)
  (make-data-frame
   (mapcar #'(lambda (col)
               (let ((nn (find-rename pairs (col-name col))))
                 (if nn
                     (%make-column nn
                                   (col-type col)
                                   (col-data col)
                                   (col-na-mask col))
                     col)))
           (df-columns df))))

;;; --------------------------------------------------------------------------
;;; Adding / mutating columns
;;;
;;; A "producer" is either a sequence (coerced to a column of the same
;;; length as the frame) or a function of one argument (the row index) that
;;; returns a value.

(defun column-from-producer (df name producer &key type)
  "Materialise a column named NAME for DF from PRODUCER (a sequence or a
function of the row index) and optional TYPE."
  (let* ((n (df-row-count df)))
    (cond
      ((functionp producer)
       (let ((vals (mapcar #'(lambda (i) (funcall producer i)) (iota n))))
         (make-column name vals :type (or type (infer-type vals)))))
      (t
       ;; No type requested: let make-column infer it from the sequence.
       (if type
           (make-column name producer :type type)
           (make-column name producer))))))

(defgeneric add-column (df name producer &key type)
  (:documentation
   "Return a new frame with an additional column NAME, produced by PRODUCER (a
sequence or a function of the row index)."))

(defmethod add-column ((df data-frame) name producer &key type)
  (df-with-column df (column-from-producer df name producer :type type)))

(defgeneric mutate (df &rest pairs)
  (:documentation
   "Add or replace columns in DF. Each PAIR is (NAME PRODUCER); PRODUCER is a
sequence or a function of the row index. A new value for an existing column
replaces it; otherwise the column is appended. The input frame and its columns
are not modified; a new frame is returned."))

(defmethod mutate ((df data-frame) &rest pairs)
  (let* ((cols (copy-list (df-columns df))))
    (do ((p pairs (cddr p)))
        ((null p))
      (let* ((name (coerce-name (car p)))
             (producer (cadr p))
             (new-col (column-from-producer df name producer)))
        (if (member name (df-names df) :test 'equal)
            (setf cols
                  (mapcar #'(lambda (c)
                              (if (equal (col-name c) name) new-col c))
                          cols))
            (push new-col cols))))
    (make-data-frame (nreverse cols))))

;;; --------------------------------------------------------------------------
;;; Row selection
;;;

(defgeneric slice (df &rest indices)
  (:documentation
   "Return a new frame containing the rows at the given INDICES. A single
sequence argument is treated as the index sequence; otherwise all args are
individual index integers."))

(defmethod slice ((df data-frame) &rest indices)
  (let ((indices
         (if (and (= (length indices) 1)
                  (sequencep (car indices)))
             (car indices)
             indices)))
    (df-subset-rows df (coerce indices 'list))))

(defgeneric head (df &optional n)
  (:documentation
   "Return the first N rows of DF."))

(defmethod head ((df data-frame) &optional (n 5))
  (df-subset-rows df (iota (min n (df-row-count df)))))

(defgeneric tail (df &optional n)
  (:documentation
   "Return the last N rows of DF."))

(defmethod tail ((df data-frame) &optional (n 5))
  (let ((rc (df-row-count df)))
    (df-subset-rows df (iota-from (max 0 (- rc n)) rc))))

(defgeneric filter (df pred-or-mask)
  (:documentation
   "Return a new frame with the rows for which PRED-OR-MASK is true. PRED-OR-MASK
may be:
  - a function of the row (a list of the row's values, in column order);
    NOTE: the function path rebuilds the row list per row — O(rows x cols)
    allocation — which is fine at this library's scale but worth revisiting
    if frames grow large;
  - a boolean sequence (list, vector, or bit vector) the same length as the
    frame, truthiness selecting rows."))

(defmethod filter ((df data-frame) pred-or-mask)
  (let ((n (df-row-count df))
        (out nil))
    (if (functionp pred-or-mask)
        (progn
          (dotimes (i n)
            (when (funcall pred-or-mask (df-row df i))
              (push i out)))
          (df-subset-rows df (nreverse out)))
        (let ((mask pred-or-mask))
          (dotimes (i n)
            (let ((v (row-truthy mask i)))
              (when (or (eq v t) (and (numberp v) (plusp v)))
                (push i out))))
          (df-subset-rows df (nreverse out))))))

(defun row-truthy (mask i)
  "Return the i-th element of a boolean mask (list, vector, or bit vector)."
  (etypecase mask
    (bit-vector (if (zerop (aref mask i)) nil t))
    (list (elt mask i))
    (vector  (aref mask i))))

;;; --------------------------------------------------------------------------
;;; Stacking and joining
;;;

(defun rbind-target-columns (tgt names)
  "Return the columns of an rbind TARGET (a data frame or a list of
columns/sequences) aligned with NAMES, or signal a clear error when the
target's shape or names disagree with the frame being stacked onto. A data
frame target must have exactly the names in NAMES, in the same order; a
list target must have exactly the length of NAMES (elements may be columns
or sequences; sequences are named by position)."
  (cond
    ((typep tgt 'data-frame)
     (let ((tnames (df-names tgt)))
       (unless (equal tnames names)
         (error "rbind: target frame columns ~{~A~^, ~} do not match ~{~A~^, ~}"
                tnames names))
       (df-columns tgt)))
    ((listp tgt)
     (unless (= (length tgt) (length names))
       (error "rbind: target list has ~A column~:P; the frame has ~A (~{~A~^, ~})"
              (length tgt) (length names) names))
     (mapcar #'(lambda (col i)
                 (if (typep col 'column)
                     col
                     (make-column (nth i names) col)))
             tgt (iota (length tgt))))
    (t
     (error "rbind: target must be a data frame or a list of columns, got ~A"
            tgt))))

(defgeneric rbind (df &rest more)
  (:documentation
   "Stack more frames below DF row-wise. Each element of MORE is a data frame
(or a list of columns) with the same columns as DF, in the same order; a
target whose shape or names disagree with DF signals a clear error. Returns
a new frame."))

(defmethod rbind ((df data-frame) &rest more)
  (let ((names (df-names df)))
    ;; Normalise each target to a list of columns aligned with DF's names,
    ;; validating shape and names up front (rbind-target-columns), so a
    ;; mismatch errors clearly instead of failing cryptically deep inside
    ;; concatenate-columns.
    (let ((targets
           (mapcar #'(lambda (tgt) (rbind-target-columns tgt names))
                   more)))
      (make-data-frame
       (mapcar #'(lambda (idx)
                   (concatenate-columns
                    (append (list (df-column df (nth idx names)))
                            (mapcar #'(lambda (tcols) (nth idx tcols))
                                    targets))
                    names))
               (iota (length names)))))))

(defun concatenate-columns (cols names)
  "Concatenate a list of equal-named columns of the same type into one
column of length equal to their total length, preserving NAs."
  (let* ((name (col-name (car cols)))
         (type (col-type (car cols)))
         (total (reduce #'+ cols :key #'col-length))
         (etype (type-element-type type))
         (init (%column-initial-element etype))
         (vec (make-array total :element-type etype :initial-element init))
         (mask (make-array total :element-type '(unsigned-byte 8)
                           :initial-element 0)))
    (let ((pos 0))
      (dolist (col cols)
        (let ((n (col-length col)))
          (dotimes (j n)
            (let ((src (+ pos j)))
              (if (col-null-p col j)
                  (setf (aref mask src) 1)
                  (setf (aref vec src) (col-ref col j)))))
          (incf pos n))))
    (%make-column name
                  type
                  vec
                  (if (any-nonzero mask) mask nil))))

(defgeneric cbind (df &rest cols)
  (:documentation
   "Bind more columns to DF column-wise. Each element of COLS is a column, a
sequence (named COL-1, COL-2, ...), or a (NAME . SEQUENCE) cons. Returns a NEW
frame; DF and its columns are not modified (copy-on-modify)."))

(defmethod cbind ((df data-frame) &rest cols)
  ;; Accumulate the new column list in a local ACC built with APPEND
  ;; (which copies, never mutating its inputs), so the input frame and its
  ;; columns stay intact. The original frame DF is only read, never setf'd.
  (let ((acc (df-columns df)))
    (dolist (spec cols)
      (let ((new-col
              (etypecase spec
                (column spec)
                (cons
                 (make-column (car spec) (cdr spec)))
                (sequence
                 (make-column (format nil "COL-~A" (1+ (length acc)))
                              spec)))))
      (setf acc (append acc (list new-col)))))
    (make-data-frame acc)))

;;; --------------------------------------------------------------------------
;;; Grouping and aggregation
;;;

(defclass grouping ()
  ((keys)     ; key column names (strings)
   (df)
   (groups))) ; (KEY-VECTOR . ROW-INDICES)

;;; Accessors (hand-written).
(defun grouping-keys (g) (slot-value g 'keys))
(defun grouping-df (g) (slot-value g 'df))
(defun grouping-groups (g) (slot-value g 'groups))

;; The slots are kept plain (no defclass slot options); each instance is
;; built with a no-arg make-instance plus setf on slot-value (the %make-*
;; helpers), with hand-written accessors, for portability.

(defun %make-grouping (keys df groups)
  "Build a GROUPING with the given KEYS, DF, and GROUPS. No-arg
make-instance plus setf on slot-value, as above."
  (let ((g (make-instance 'grouping)))
    (setf (slot-value g 'keys) keys
          (slot-value g 'df) df
          (slot-value g 'groups) groups)
    g))

(defgeneric group-by (df &rest keys)
  (:documentation
   "Partition DF into groups by the values of the named KEY columns. Returns a
GROUPING object. Groups are returned in first-seen key order."))

(defmethod group-by ((df data-frame) &rest keys)
  (let* ((key-names (mapcar #'coerce-name keys))
         (key-cols (mapcar #'(lambda (kn) (df-column df kn)) key-names))
         (n (df-row-count df))
         (groups (make-hash-table :test 'equal))
         (order nil))
    (dotimes (i n)
      (let ((key (mapcar #'(lambda (col) (col-ref col i)) key-cols)))
        (if (gethash key groups)
            (setf (gethash key groups)
                  (cons i (gethash key groups)))
            (progn
              (push key order)
              (setf (gethash key groups) (list i))))))
    ;; Deterministic ordering: by first-seen key, ascending index. Do not rely
    ;; on maphash iteration order (implementation-specific); iterate over the
    ;; recorded first-seen order instead.
    (let ((out nil))
      (dolist (key (nreverse order))
        (let ((val (gethash key groups)))
          (push (cons key (sort (copy-list val) #'<)) out)))
      (%make-grouping key-names df (nreverse out)))))


;;; Aggregation primitives ----------------------------------------------------

(defun aggr-count (xs)
  "Number of non-NA values in XS."
  (count-if #'(lambda (x) (not (null x))) xs))

(defun aggr-sum (xs)
  "Sum of the non-NA values in XS."
  (reduce #'+ (remove nil xs) :initial-value 0))

(defun aggr-mean (xs)
  "Mean of the non-NA values in XS, as a double-float (R-style), or NIL if
none."
  (let* ((present (remove nil xs))
         (c (length present)))
    (if (zerop c)
        nil
        (/ (reduce #'+ present :initial-value 0.0d0) c))))

(defun aggr-min (xs)
  "Minimum of the non-NA values in XS, or NIL if none."
  (let ((present (remove nil xs)))
    (if present (reduce #'min present) nil)))

(defun aggr-max (xs)
  "Maximum of the non-NA values in XS, or NIL if none."
  (let ((present (remove nil xs)))
    (if present (reduce #'max present) nil)))

(defparameter *aggregations*
  (let ((tbl (make-hash-table :test 'equal)))
    (setf (gethash :count tbl) #'aggr-count)
    (setf (gethash :sum tbl)   #'aggr-sum)
    (setf (gethash :mean tbl)  #'aggr-mean)
    (setf (gethash :min tbl)   #'aggr-min)
    (setf (gethash :max tbl)   #'aggr-max)
    tbl)
  "Map from aggregation keyword to a function applied to a column's values.

INVARIANT: no two keywords may map to the same function — agg-token
relies on this (it scans the table with maphash, whose iteration order
is implementation-specific, and keeps the LAST keyword whose value is eq
to the function; with a unique value per keyword the scan order does
not matter). If an alias is ever added (e.g. :average -> aggr-mean),
agg-token's result becomes order-dependent and must be reworked (e.g.
by keeping a keyword->token alist alongside the table).")

(defun numeric-p-type (type)
  "True when the column type TYPE is numeric."
  (member type '(:fixnum :integer :single-float :double-float :float)
          :test 'equal))

(defun resolve-agg-fun (fun col-name)
  "Resolve FUN for the column named COL-NAME (a string). FUN is an aggregation
keyword (:count :sum :mean :min :max), a function, or a hash table mapping
column names to a keyword/function. When FUN is a hash table and COL-NAME is
absent, the default is :mean. A function is returned as-is (checked before
the table lookup, so a function stored in the table is never compared against
the keyword keys of *aggregations*); a keyword is resolved via *aggregations*.
Signals an error for an unknown keyword."
  (let ((f (if (hash-table-p fun)
               (gethash col-name fun :mean)
               fun)))
    (if (functionp f)
        f
        (or (gethash f *aggregations*)
            (error "Unknown aggregation: ~A" f)))))

(defun agg-token (f)
  "Return the naming token for an aggregation function: the name of the
keyword that maps to F in *aggregations*, or the string FN if F is not a
built-in aggregation function. Correct only under the *aggregations*
invariant (one function per keyword); see the note there."
  (let ((token "FN"))
    (maphash #'(lambda (k v)
                 (when (eq v f)
                   (setf token (symbol-name k))))
              *aggregations*)
    token))

(defgeneric aggregate (df keys &key fun columns)
  (:documentation
   "Aggregate DF by KEY columns. FUN is an aggregation keyword (:count :sum
:mean :min :max), a function, or a hash table mapping target column names to
a keyword/function. Aggregation is applied to the non-key columns named by
COLUMNS, or, when COLUMNS is not given, to every non-key numeric column.
Returns a new frame with one row per group: the key columns followed by the
aggregated columns (named <COLUMN>-<FUN>). NAs are ignored."))

(defmethod aggregate ((df data-frame) keys &key (fun :mean) (columns nil columns-p))
  (let* ((g (group-by df keys))
         (df-cols (df-columns df))
         (key-names (grouping-keys g))
         (group-list (grouping-groups g))
         (target-cols
           (if columns-p
               (mapcar #'(lambda (c) (df-column df c)) columns)
               (remove-if-not
                #'(lambda (col)
                    (and (numeric-p-type (col-type col))
                         (not (member (col-name col) key-names :test 'equal))))
                df-cols)))
         (key-cols
           (mapcar #'(lambda (kn)
                       (let ((col (df-column df kn)))
                         (make-column
                          (col-name col)
                          (mapcar #'(lambda (grp)
                                      (elt (car grp)
                                           (position kn key-names :test 'equal)))
                                  group-list))))
                   key-names))
         (agg-cols
           (mapcar #'(lambda (tcol)
                       (let* ((f (resolve-agg-fun fun (col-name tcol)))
                              (name (format nil "~A-~A"
                                             (col-name tcol) (agg-token f))))
                         (make-column
                          name
                          (mapcar #'(lambda (grp)
                                      (funcall f
                                               (mapcar #'(lambda (i)
                                                           (col-ref tcol i))
                                                        (cdr grp))))
                                  group-list))))
                   target-cols)))
    (make-data-frame (append key-cols agg-cols))))
