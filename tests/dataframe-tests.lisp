;;;; tests/dataframe-tests.lisp
;;;;
;;;; Tests for cl-dataframe. Uses a small, fixed "iris"-style frame so the
;;;; expectations are easy to follow.
;;;;
;;;; Convention: every check is written in the explicit FiveAM form
;;;;
;;;;   (is (equal EXPECTED ACTUAL))
;;;;
;;;; i.e. a single, uniform predicate (EQUAL) applied to two arguments, so a
;;;; failure prints both the expected and the actual value. No per-case
;;;; predicate guessing.

(in-package #:cl-dataframe/tests)

;;; A small canonical data frame, built once and reused.
;;;
;;;   NAME    GROUP  HEIGHT
;;;   a       1      10.0
;;;   b       1      20.0
;;;   c       2      30.0
;;;   d       2      40.0
;;;   e       3      50.0

(defun iris-frame ()
  (from-list-of-lists
   (list '("a" "b" "c" "d" "e")
         '(1 1 2 2 3)
         '(10.0d0 20.0d0 30.0d0 40.0d0 50.0d0))
   '("NAME" "GROUP" "HEIGHT")))

;;; --------------------------------------------------------------------------
;;; should-error
;;;
;;; FiveAM 20241012 does not export a should-error macro, so we define a
;;; small local one. It asserts that FORM signals a condition of the given
;;; TYPE (default ERROR), and integrates with FiveAM via IS so the result
;;; appears in the test report. Returns T when an error of the expected type
;;; was signalled, NIL otherwise.

(defmacro should-error (form &optional (type 'error))
  "Assert that evaluating FORM signals a condition of type TYPE (which
defaults to ERROR). Integrates with FiveAM via IS so it appears in the
test report. Returns T when an error of the expected type was signalled, NIL
otherwise. When TYPE is ERROR (the default) any signalled error suffices;
otherwise the signalled condition must be of that type."
  (let ((signalled (gensym "SIGNALLED"))
        (caught (gensym "CAUGHT"))
        (reason (format nil "Expected ~S to signal ~S" form type)))
    `(let ((,signalled nil)
           (,caught nil))
       (handler-case
           ,form
         (error (c)
          (setf ,signalled t ,caught c)))
       (is (and ,signalled
                ,(if (eq type 'error)
                     't
                     `(typep ,caught (quote ,type))))
           ,reason))))

;;; --------------------------------------------------------------------------
;;; Type inference
;;;

(in-suite :cl-dataframe)

(test type-inference/empty
  (is (equal :object (infer-type '()))))

(test type-inference/fixnum
  (is (equal :fixnum (infer-type '(1 2 3)))))

(test type-inference/mixed-integer
  (is (equal :fixnum (infer-type '(1 2 10000000000))))) ;; 10000000000 is a fixnum on 64-bit

(test type-inference/double
  (is (equal  :double-float (infer-type '(1.0d0 2.0d0)))))

(test type-inference/single
  (is (equal  :single-float (infer-type '(1.0s0 2.0s0)))))

(test type-inference/float-beats-integer
  (is (equal  :double-float (infer-type '(1 2.0d0)))))

(test type-inference/string
  (is (equal  :string (infer-type '("a" "b")))))

(test type-inference/char
  (is (equal  :char (infer-type (list #\a #\b)))))

(test type-inference/boolean
  (is (equal  :boolean (infer-type '(t nil)))))

(test type-inference/object
  (is (equal  :string (infer-type '(1 "x"))))) ;; R-style widening to string

(test type-inference/ignores-na
  (is (equal  :fixnum (infer-type '(1 nil 3)))))

;;; --------------------------------------------------------------------------
;;; Typed vectors (the storage primitive)
;;;
;;; A typed vector is a CL vector plus a declared element type. These tests
;;; stay on the EXPORTED typed-vector API: tv-make, tv-data, tv-type,
;;; tv-length, tv-coerce, plus the exported helpers type-element-type,
;;; type-from-element-type, coerce-value and *all-types*. tv-from-list is a
;;; local helper built from that exported surface so the test bodies read
;;; cleanly.
;;;
;;; Note on data comparison: `equal` does not compare vector contents in this
;;; build, so every underlying-vector comparison coerces to a list first
;;; (and `equal` is applied to two lists).
;;;

(defun tv-from-list (type values)
  "Test helper: a typed vector of type-spec TYPE filled from the elements of
VALUES, built on the exported API (tv-make + setf on tv-data, element by
element via coerce-value / type-element-type). Stays within the public
typed-vector surface. VALUES may contain NA markers (nil), which are stored
as-is."
  (let* ((elem (type-element-type type))
         (n (length values))
         ;; tv-make requires an INITIAL-ELEMENT; supply a type-appropriate
         ;; fill value from the first element (nil for an empty vector).
         (init (if (zerop n) nil (coerce-value (elt values 0) elem)))
         (tv (tv-make type n init))
         (data (tv-data tv)))
    (dotimes (i n)
      (setf (aref data i) (coerce-value (elt values i) elem)))
    tv))

(test typed-vector/make-empty
  ;; tv-make takes three REQUIRED arguments; an empty vector is size 0.
  (let ((tv (tv-make :object 0 nil)))
    (is (equal  t   (tv-type tv)))        ;; :object resolves to element type t
    (is (equal  0   (tv-length tv)))
    (is (equal  0   (length (tv-data tv))))
    (is (equal  '()  (coerce (tv-data tv) 'list)))))

(test typed-vector/initial-element-required
  ;; Omitting INITIAL-ELEMENT (or SIZE) is a programming error: tv-make
  ;; requires all three arguments.
  (should-error (tv-make :object 3))
  (should-error (tv-make :object)))

(test typed-vector/make-size-and-initial-element
  (let ((tv (tv-make :double-float 3 0.0d0)))
    (is (equal  'double-float (tv-type tv)))
    (is (equal  3 (tv-length tv)))
    (is (equal  '(0.0d0 0.0d0 0.0d0) (coerce (tv-data tv) 'list)))))

(test typed-vector/make-accepts-raw-element-type
  ;; tv-make tolerates a raw array element type as well as a type-spec keyword.
  (let ((tv (tv-make 'double-float 2 0.0d0)))
    (is (equal  'double-float (tv-type tv)))
    (is (equal  2 (tv-length tv)))))

(test typed-vector/make-boolean-element-type
  ;; :boolean resolves to the CL element type '(member t nil).
  (let ((tv (tv-make :boolean 3 nil)))
    (is (equal  '(member t nil) (tv-type tv)))
    (is (equal  3 (tv-length tv)))))

(test typed-vector/float-alias
  ;; :float is an alias of :double-float.
  (is (equal  'double-float (tv-type (tv-make :float 1 0.0d0)))))

(test typed-vector/length-matches-data
  (let ((tv (tv-from-list :fixnum '(1 2 3 4))))
    (is (equal  4 (tv-length tv)))
    (is (equal  4 (length (tv-data tv))))))

(test typed-vector/type-homogeneous-data
  (let ((tv (tv-from-list :double-float '(1 2 3))))
    ;; tv-from-list coerces each element, so the stored data is homogeneous.
    (is (equal  'double-float (tv-type tv)))
    (is (equal  '(1.0d0 2.0d0 3.0d0) (coerce (tv-data tv) 'list)))))

(test typed-vector/coerce-double-to-fixnum
  (let* ((src (tv-from-list :double-float '(1.0d0 2.0d0 3.0d0)))
         (out (tv-coerce src :fixnum)))
    (is (equal  'fixnum (tv-type out)))
    (is (equal  '(1 2 3) (coerce (tv-data out) 'list)))
    ;; copy-on-modify: the source is untouched.
    (is (equal  'double-float (tv-type src)))
    (is (equal  '(1.0d0 2.0d0 3.0d0) (coerce (tv-data src) 'list)))))

(test typed-vector/coerce-double-to-single
  (let* ((src (tv-from-list :double-float '(1.0d0 2.0d0)))
         (out (tv-coerce src :single-float)))
    (is (equal  'single-float (tv-type out)))
    (is (equal  2 (tv-length out)))))

(test typed-vector/coerce-to-object
  (let* ((src (tv-from-list :fixnum '(1 2)))
         (out (tv-coerce src :object)))
    (is (equal  t (tv-type out)))
    (is (equal  2 (tv-length out)))))

(test typed-vector/coerce-copy-on-modify
  ;; Coercing must not mutate the source's underlying vector, nor share it.
  (let* ((src (tv-from-list :double-float '(5.0d0 6.0d0)))
         (src-data (tv-data src)))
    (let ((out (tv-coerce src :object)))
      (is (not (eq (tv-data out) src-data)))      ;; distinct vectors
      (is (equal  '(5.0d0 6.0d0) (coerce src-data 'list))))))

;;; --------------------------------------------------------------------------
;;; Type-spec helpers
;;;

(test typed-vector/type-element-type
  (is (equal  'double-float     (type-element-type :double-float)))
  (is (equal  t                (type-element-type :object)))
  (is (equal  'fixnum           (type-element-type :fixnum)))
  (is (equal  '(member t nil)   (type-element-type :boolean)))
  (is (equal  'double-float     (type-element-type :float))))

(test typed-vector/type-element-type-unknown-errors
  (should-error (type-element-type :bogus)))

(test typed-vector/type-from-element-type
  (is (equal  :object       (type-from-element-type 't)))
  (is (equal  :fixnum       (type-from-element-type 'fixnum)))
  (is (equal  :double-float (type-from-element-type 'double-float)))
  (is (equal  :boolean      (type-from-element-type '(member t nil)))))

(test typed-vector/all-types
  ;; *all-types* is the canonical set of recognised type-specs (9 entries,
  ;; including the :float alias).
  (is (equal  9 (length *all-types*)))
  (is (member :fixnum *all-types* :test 'equal))
  (is (member :float  *all-types* :test 'equal)))

(test typed-vector/coerce-value-string
  (is (equal  "5" (coerce-value 5 'string)))
  (is (equal  "x" (coerce-value "x" 'string))))

(test typed-vector/coerce-value-char
  (is (equal  #\a (coerce-value "ab" 'character)))
  (is (equal  #\z (coerce-value #\z 'character))))

(test typed-vector/coerce-value-boolean
  (is (equal  t   (coerce-value 1 '(member t nil))))
  (is (equal  nil (coerce-value 0 '(member t nil))))
  (is (equal  nil (coerce-value nil '(member t nil)))))

(test typed-vector/coerce-value-numbers
  (is (equal  3        (coerce-value 2.9 'fixnum)))
  (is (equal  3.0d0    (coerce-value 3 'double-float)))
  (is (equal  1.0s0    (coerce-value 1 'single-float))))

;;; --------------------------------------------------------------------------
;;; Columns and NA handling
;;;

(test column/basic
  (let ((c (make-column "X" '(1 2 3))))
    (is (equal  "X" (col-name c)))
    (is (equal  :fixnum (col-type c)))
    (is (equal  3 (col-length c)))
    (is (equal  1 (col-ref c 0)))
    (is (equal  3 (col-ref c 2)))))

(test column/na-from-nil
  (let ((c (make-column "X" '(1 nil 3))))
    (is (equal  nil (col-null-p c 0)))
    (is (equal  t   (col-null-p c 1)))
    (is (equal  nil (col-ref c 1)))
    (is (equal  3   (col-length c)))))

(test column/na-marker
  (let ((c (make-column "X" (list 1 *na* 3))))
    (is (equal  t (col-null-p c 1)))
    (is (equal  1 (col-ref c 0)))))

(test column/setf
  (let ((c (make-column "X" '(1 2 3))))
    (setf (col-ref c 1) 99)
    (is (equal  99 (col-ref c 1)))))

(test column/setf-creates-mask
  (let ((c (make-column "X" '(1 2 3))))
    (setf (col-ref c 0) nil)
    (is (equal  t (col-null-p c 0)))))

(test column/explicit-type
  (let ((c (make-column "X" '(1 2 3) :type :double-float)))
    (is (equal  :double-float (col-type c)))
    (is (equal  3.0d0 (col-ref c 2)))))

(test column/boolean
  (let ((c (make-column "FLAG" '(t nil t))))
    (is (equal  :boolean (col-type c)))
    (is (equal  t (col-ref c 0)))
    (is (equal  nil (col-ref c 1)))))

(test column/string
  (let ((c (make-column "S" '("aa" "bb"))))
    (is (equal  :string (col-type c)))
    (is (equal  "aa" (col-ref c 0)))))

;;; --------------------------------------------------------------------------
;;; Data frames
;;;

(test df/shape
  (let ((df (iris-frame)))
    (is (equal  5 (df-row-count df)))
    (is (equal  3 (second (df-shape df))))
    (is (equal  '("NAME" "GROUP" "HEIGHT") (df-names df)))))

;; DECISION (Epic A, Q-REPR): df-names returns a LIST of strings, not a
;; vector. This test locks that in so a future change to a vector
;; representation is caught here rather than silently breaking every
;; df-names comparison. A vector would be more R-like (names() is a
;; character vector) but is deliberately NOT the chosen representation.
(test df/names-is-a-list
  (let ((df (iris-frame)))
    (is (listp (df-names df)))
    (is (not (vectorp (df-names df))))))

(test df/df-row
  (let ((df (iris-frame)))
    (is (equal  '("a" 1 10.0d0) (df-row df 0)))
    (is (equal  '("e" 3 50.0d0) (df-row df 4)))))

(test df/column-access
  (let ((df (iris-frame)))
    (is (equal  '(10.0d0 20.0d0 30.0d0 40.0d0 50.0d0)
		(coerce (col-data (df-column df "HEIGHT")) 'list)))))

(test df/positional-column-access
  (let ((df (iris-frame)))
    ;; 0-based integer index returns the same columns as the names.
    (is (equal  "NAME" (col-name (df-column df 0))))
    (is (equal  "HEIGHT" (col-name (df-column df 2))))
    ;; df-column-p: valid index returns the column; out-of-range and negative
    ;; indices return NIL.
    (is (not (null (df-column-p df 1))))
    (is (null (df-column-p df 3)))
    (is (null (df-column-p df -1)))
    ;; df-column errors on a negative or out-of-range index.
    (signals column-index-out-of-range (df-column df 3))
    (signals column-index-out-of-range (df-column df -1))
    ;; Inheritance: verbs built on df-column accept integer indices.
    (is (equal  '("NAME" "HEIGHT")
               (df-names (select df 0 2))))))

(test df/column-mismatch-errors
  (should-error
   (make-data-frame
    (list (make-column "A" '(1 2 3))
          (make-column "B" '(1 2)))
    'column-length-mismatch)))

(test df/unknown-column-errors
      (signals unknown-column
	       (df-column (iris-frame) "NOPE")))

  ;; (should-error
  ;;  (df-column (iris-frame) :nope)
  ;;  'unknown-column))

(test df/duplicate-names-error
  (should-error
   (make-data-frame
    (list (make-column "A" '(1 2))
          (make-column "A" '(3 4))))))

(test df/from-list-of-lists-auto-names
  (let ((df (from-list-of-lists (list '(1 2) '(3 4)))))
    (is (equal  '("COL1" "COL2")
               (df-names df)))))

(test df/as-list-of-lists
  ;; Each element is a (VECTOR . NA-MASK) pair; iris-frame has no NAs, so
  ;; the mask is NIL and the vector holds the values.
  (let ((df (iris-frame)))
    (is (every #'equal '("a" "b" "c" "d" "e")
               (car (first (as-list-of-lists df)))))))

(test df/as-list-of-lists-preserves-na
  ;; Regression: as-list-of-lists used to return bare vectors with NAs
  ;; rendered as the type's filler value, so a NA in a fixnum column came
  ;; back as 0 — indistinguishable from a real zero. It now returns
  ;; (VECTOR . NA-MASK) pairs: the vector keeps the filler at NA positions
  ;; and the mask marks them exactly; a column with no NAs gets a NIL
  ;; mask. The mask is a COPY, so mutating the result cannot touch the
  ;; input frame.
  (let* ((df (make-data-frame
              (list (make-column "x" (list 1 *na* 3))
                    (make-column "y" (list 1 2 3)))))
         (out (as-list-of-lists df))
         (x (first out))
         (y (second out)))
    ;; NA column: mask present, position 1 marked, filler at the NA slot.
    (is (equal t (not (null (cdr x)))))
    (is (equal 1 (aref (cdr x) 1)))
    (is (equal 0 (aref (car x) 1)))
    (is (equal 1 (aref (car x) 0)))
    (is (equal 3 (aref (car x) 2)))
    ;; NA-free column: NIL mask.
    (is (equal nil (cdr y)))
    ;; The mask is a copy: mutating it leaves the input column untouched.
    (setf (aref (cdr x) 1) 0)
    (is (equal 1 (aref (cl-dataframe::col-na-mask (df-column df "x")) 1)))))

;;; --------------------------------------------------------------------------
;;; Verbs: selection
;;;

(test select/single
  (let ((df (iris-frame)))
    (is (equal  '("HEIGHT") (df-names (select df "HEIGHT"))))))

(test select/reorder
  (let ((df (iris-frame)))
    (is (equal  '("HEIGHT" "GROUP" "NAME")
		(df-names (select df "HEIGHT" "GROUP" "NAME"))))))

(test drop-columns
  (let ((df (iris-frame)))
    (is (equal  '("GROUP" "HEIGHT")
		(df-names (drop-columns df "NAME"))))))

(test rename-columns
  (let ((df (iris-frame)))
    (is (equal  '("LABEL" "GROUP" "HEIGHT")
		(df-names (rename-columns df "NAME" "LABEL")))))
  ;; Original frame untouched.
  (let ((df (iris-frame)))
    (rename-columns df "NAME" "LABEL")
    (is (equal  '("NAME" "GROUP" "HEIGHT") (df-names df)))))

;;; --------------------------------------------------------------------------
;;; Verbs: mutating / adding columns
;;;

(test add-column/function
  (let ((df (iris-frame)))
    (let ((out (add-column df "DOUBLE"
                           #'(lambda (i)
                               (* 2 (col-ref (df-column df "HEIGHT") i))))))
      (is (equal  5 (df-row-count out)))
      (is (equal  20.0d0 (col-ref (df-column out "DOUBLE") 0))))))

(test add-column/sequence
  (let ((df (iris-frame)))
    (let ((out (add-column df "LABEL" '("x" "y" "z" "w" "v"))))
      (is (equal  "LABEL" (find "LABEL" (df-names out) :test 'equal)))
      (is (equal  "z" (col-ref (df-column out "LABEL") 2))))))

(test mutate/replace
      (let* ((df (iris-frame))
	     (out (mutate df
			  "HEIGHT" #'(lambda (i)
				      (col-ref (df-column df "HEIGHT") i)))))
	(is (equal  50.0d0 (col-ref (df-column out "HEIGHT") 4)))))

(test mutate/add-and-replace
  (let ((df (iris-frame)))
    (let ((out (mutate df
                       "SQ" #'(lambda (i)
                               (let ((h (col-ref (df-column df "HEIGHT") i)))
                                 (* h h)))
                       "GROUP" #'(lambda (i)
                                  (1+ (col-ref (df-column df "GROUP") i))))))
      (is (equal  100.0d0 (col-ref (df-column out "SQ") 0)))
      (is (equal  2 (col-ref (df-column out "GROUP") 0)))
      ;; Original untouched.
      (is (equal  1 (col-ref (df-column df "GROUP") 0))))))

;;; --------------------------------------------------------------------------
;;; Verbs: row selection
;;;

(test slice
  (let ((df (iris-frame)))
    (let ((out (slice df 1 3)))
      (is (equal  2 (df-row-count out)))
      (is (equal  "b" (first (df-row out 0))))
      (is (equal  "d" (first (df-row out 1)))))))

(test head
  (let ((df (iris-frame)))
    (is (equal  3 (df-row-count (head df 3))))))

(test tail
  (let ((df (iris-frame)))
    (is (equal  "d" (first (df-row (tail df 2) 0))))
    (is (equal  "e" (first (df-row (tail df 2) 1))))))

(test filter/predicate
  (let ((df (iris-frame)))
    (let ((out (filter df #'(lambda (r) (> (third r) 25.0d0)))))
      (is (equal  '(30.0d0 40.0d0 50.0d0)
		  (coerce (col-data (df-column out "HEIGHT")) 'list)))
      (is (equal  3 (df-row-count out))))))

(test filter/boolean-mask
  (let ((df (iris-frame)))
    (let ((out (filter df (list t nil t nil t))))
      (is (equal  3 (df-row-count out)))
      (is (equal  '("a" "c" "e")
		  (coerce (col-data (df-column out "NAME")) 'list))))))

;;; -------------------------------------------------------------------
;;; Stacking
;;;

(test rbind
  (let* ((df1 (from-list-of-lists (list '(1 2)) '("A")))
         (df2 (from-list-of-lists (list '(3 4)) '("A"))))
    (let ((out (rbind df1 df2)))
      (is (equal  4 (df-row-count out)))
      (is (equal  '(1 2 3 4) (coerce (col-data (df-column out "A")) 'list))))))

(test cbind
  (let* ((df (iris-frame))
         (orig-cols (df-columns df)))
    (let ((out (cbind df (make-column "ONE" '(1 1 1 1 1)))))
      ;; Result shape.
      (is (equal  4 (length (df-columns out))))
      (is (equal  "ONE" (find "ONE" (df-names out) :test 'equal)))
      ;; Immutability: cbind returns a new frame and leaves the input frame
      ;; and its column list untouched.
      (is (not (eq df out)))
      (is (equal  3 (length (df-columns df))))
      (is (eq orig-cols (df-columns df))))))

;;; --------------------------------------------------------------------------
;;; Grouping and aggregation
;;;

(test group-by
  (let* ((df (iris-frame))
         (g (group-by df "GROUP")))
    (is (equal  3 (length (grouping-groups g))))
    (is (equal  2 (length (cdr (first (grouping-groups g))))))))

(test aggregate/mean
  (let* ((df (iris-frame))
         (out (aggregate df "GROUP" :fun :mean)))
    (is (equal  '("GROUP" "HEIGHT-MEAN") (df-names out)))
    ;; Group 1: (10,20)/2 = 15.0
    (is (equal  15.0d0 (col-ref (df-column out "HEIGHT-MEAN") 0)))
    ;; Group 2: (30,40)/2 = 35.0
    (is (equal  35.0d0 (col-ref (df-column out "HEIGHT-MEAN") 1)))
    ;; Group 3: 50.0
    (is (equal  50.0d0 (col-ref (df-column out "HEIGHT-MEAN") 2)))))

(test aggregate/sum-and-count
  (let* ((df (iris-frame))
         (out (aggregate df "GROUP"
                         :fun (make-hash-table :test 'equal)
                         :columns '("HEIGHT"))))
    ;; No per-column fun given; default :mean.
    (is (equal  3 (df-row-count out)))))

(test aggregate/sum
  (let* ((df (iris-frame))
         (out (aggregate df "GROUP" :fun :sum)))
    (is (equal  30.0d0 (col-ref (df-column out "HEIGHT-SUM") 0)))
    (is (equal  70.0d0 (col-ref (df-column out "HEIGHT-SUM") 1)))))

(test aggregate/custom-function
  (let* ((df (iris-frame))
         (out (aggregate df "GROUP" :fun #'(lambda (xs)
                                            (reduce #'+ xs :initial-value 0.0d0)))))
    ;; group-mean replaced by a custom fn: sum of heights.
    (is (equal  30.0d0 (col-ref (df-column out "HEIGHT-FN") 0)))))

;;; --------------------------------------------------------------------------
;;; NA propagation through verbs
;;;

(test na-preserved-through-slice
  (let* ((df (from-list-of-lists
              (list '(1 nil 3) '(4 5 6))
              '("X" "Y")))
         (out (slice df 1 2)))
    (is (equal  t (col-null-p (df-column out "X") 0)))
    (is (equal  3 (col-ref (df-column out "X") 1)))))

;;; --------------------------------------------------------------------------
;;; Printing
;;;
;;; print-data-frame renders an R-style table to a stream. These tests catch
;;; regressions in the rendered "NAME (TYPE)" header, the row-truncation
;;; ellipsis, and NA rendering. A string-output stream keeps the assertions
;;; side-effect-free.

(test print/header-is-name-type
  ;; The header line shows "NAME (TYPE)" per column.
  (let* ((df (iris-frame))
         (s (make-string-output-stream)))
    (print-data-frame df s)
    (let ((out (get-output-stream-string s)))
      (is (equal t (not (null (search "NAME (STRING)" out)))))
      (is (equal t (not (null (search "GROUP (FIXNUM)" out)))))
      (is (equal t (not (null (search "HEIGHT (DOUBLE-FLOAT)" out))))))))

(test print/truncates-rows-with-ellipsis
  ;; With N < row count, only N rows print and a "... N more row(s)" ellipsis
  ;; marks the rest. Guards the positional (DF STREAM N) call.
  (let* ((df (from-list-of-lists
              (list '(1 2 3 4 5 6) '(10 20 30 40 50 60))
              '("X" "Y")))
         (s (make-string-output-stream)))
    (print-data-frame df s 3)
    ;; 6 rows, 3 shown -> 3 more.
    (is (equal t (not (null (search "... 3 more rows" (get-output-stream-string s))))))))

(test print/na-renders-as-na
  ;; A missing value prints as the literal "NA".
  (let* ((df (from-list-of-lists (list (list 1 nil 3)) '("X")))
         (s (make-string-output-stream)))
    (print-data-frame df s)
    (is (equal t (not (null (search "NA" (get-output-stream-string s))))))))

(test aggregate/ignores-na
  (let* ((df (from-list-of-lists
              (list '(1 1 2 2) (list 10.0d0 *na* 30.0d0 40.0d0))
              '("G" "V")))
         (out (aggregate df "G" :fun :mean)))
    ;; Group 1: only 10.0d0 is present -> 10.0
    (is (equal  10.0d0 (col-ref (df-column out "V-MEAN") 0)))
    ;; Group 2: (30+40)/2 = 35.0
    (is (equal  35.0d0 (col-ref (df-column out "V-MEAN") 1)))))


;;; --------------------------------------------------------------------------
;;; Regressions
;;;
;;; Guards for previously-fixed defects. Each test names the bug it pins.

(test df/column-length-mismatch-report-slots
  ;; Regression: check-equal-lengths used to pass the whole (NAME . LENGTH)
  ;; cons list to :lengths and a cons to :column, so the report read
  ;; "Column (B . 2) has length ((B . 2)); ...". The condition must now
  ;; carry the offending column's NAME (a string) and LENGTH (an integer)
  ;; in separate slots, and the report must read cleanly. The slot readers
  ;; are internal, so they are referenced with the qualified name.
  (let ((cmm
          (handler-case
              (make-data-frame
               (list (make-column "A" '(1 2 3))
                     (make-column "B" '(1 2))))
            (column-length-mismatch (c) c))))
    (is (equal "B" (cl-dataframe::cmm-column cmm)))
    (is (equal 2 (cl-dataframe::cmm-lengths cmm)))
    (let ((msg (format nil "~A" cmm)))
      (is (equal t (not (null (search "Column B has length 2" msg))))))))

(test print/print-object-tag-then-table
  ;; Regression: print-object emitted the "#<data-frame ...>" tag with no
  ;; trailing newline, gluing the R-style table onto the same line. The tag
  ;; must now occupy its own line, followed by the table. An explicit string
  ;; stream is used (not with-output-to-string): in this environment the
  ;; latter does not rebind *standard-output*, so (print df) would escape
  ;; to the terminal.
  (let* ((df (iris-frame))
         (s (make-string-output-stream)))
    (print df s)
    (let ((out (get-output-stream-string s)))
      (is (equal t (not (null (search "#<data-frame 5 x 3:" out)))))
      (is (equal t (not (null (search "NAME (STRING)" out)))))
      ;; The tag line ends at the closing ">" with a newline next (or end).
      (let ((gt (position #\> out :test #'char=)))
        (is (equal t
                   (or (char= (char out (1+ gt)) #\Newline)
                       (= (1+ gt) (length out)))))))))

(test col/set-nil-is-a-value-in-object-columns
  ;; Regression: col-set! used to mark NIL as NA in EVERY column type,
  ;; contradicting the model enforced by make-column, where NIL is a
  ;; legitimate value in an :object column. NIL stored into an :object
  ;; column must stay a value: no NA mask is created and col-null-p stays
  ;; NIL. The *na* marker, by contrast, sets NA in every column type
  ;; (matching make-column, where an na-mark entry is NA regardless of
  ;; type).
  (let ((col (make-column "s" (list "a" "b" "c") :type :object)))
    (col-set! col 1 nil)
    (is (equal nil (cl-dataframe::col-na-mask col)))
    (is (equal nil (col-null-p col 1)))
    (is (equal nil (col-ref col 1)))
    ;; NIL round-trips: the stored value is still NIL, not a mask bit.
    (is (equal nil (aref (col-data col) 1)))
    ;; The *na* marker sets NA even in an :object column.
    (col-set! col 2 *na*)
    (is (equal t (col-null-p col 2)))))

(test col/set-na-clears-the-data-slot
  ;; Regression: col-set! used to leave the previous value in the data
  ;; vector when marking a position NA, so col-data (exported) could leak
  ;; a stale value. Setting NA must reset the slot to the type's filler
  ;; (0 for a numeric column, NIL for an :object column).
  (let ((num (make-column "x" (list 1 2 3))))
    (col-set! num 1 nil)
    (is (equal t (col-null-p num 1)))
    (is (equal 0 (aref (col-data num) 1))))
  (let ((obj (make-column "s" (list "a" "b") :type :object)))
    (col-set! obj 0 *na*)
    (is (equal t (col-null-p obj 0)))
    (is (equal nil (aref (col-data obj) 0)))))

(test rbind/rejects-mismatched-targets-clearly
  ;; Regression: rbind used to fail cryptically ("Value of T in T is T,
  ;; not a LIST") or silently stack misaligned columns when a target
  ;; disagreed with the frame. Each mismatch must now signal a clear error
  ;; whose message names rbind and the offending shape: a wrong column
  ;; count, mismatched frame names, or a target that is neither a frame nor
  ;; a list. A well-formed list target must still stack correctly.
  (let ((df1 (from-list-of-lists (list '(1 2)) '("A")))
        (df3 (from-list-of-lists (list '(1 2)) '("Z"))))
    (flet ((rbind-message (thunk)
             (princ-to-string
              (handler-case (funcall thunk) (error (c) c)))))
      (let ((m1 (rbind-message #'(lambda () (rbind df1 (list '(1 2) '(3 4)))))))
        (is (equal t (not (null (search "rbind" m1)))))
        (is (equal t (not (null (search "target list has 2" m1))))))
      (let ((m2 (rbind-message #'(lambda () (rbind df1 df3)))))
        (is (equal t (not (null (search "rbind" m2)))))
        (is (equal t (not (null (search "do not match" m2))))))
      (let ((m3 (rbind-message #'(lambda () (rbind df1 42)))))
        (is (equal t (not (null (search "rbind" m3)))))
        (is (equal t (not (null (search "data frame or a list" m3)))))))
    ;; The happy path still works: a well-formed list target stacks.
    (let ((out (rbind df1 (list '(3 4)))))
      (is (equal 4 (df-row-count out)))
      (is (equal '(1 2 3 4)
                 (coerce (col-data (df-column out "A")) 'list))))))

(test col/na-mask-reconstruction-path
  ;; The reconstruction path for the (VECTOR . NA-MASK) pairs
  ;; as-list-of-lists returns: make-column with :na-mask lets the mask
  ;; alone decide missingness, so an exported pair rebuilds an identical
  ;; column — including a NA in a fixnum column, whose exported vector
  ;; holds the filler 0 at the NA slot (the mask rules, not the value).
  ;; A mask whose length disagrees with the data is an error.
  (let* ((df (make-data-frame (list (make-column "x" (list 1 *na* 3)))))
         (pair (first (as-list-of-lists df)))
         (col (make-column "x" (car pair) :na-mask (cdr pair))))
    (is (equal t (col-null-p col 1)))
    (is (equal 1 (col-ref col 0)))
    (is (equal 3 (col-ref col 2)))
    (is (equal :fixnum (col-type col)))
    ;; A boolean-style mask works too: t marks NA.
    (let ((col2 (make-column "y" (vector "a" "b") :type :object
                             :na-mask (vector nil t))))
      (is (equal nil (col-null-p col2 0)))
      (is (equal t (col-null-p col2 1)))
      (is (equal "a" (col-ref col2 0))))
    ;; Length mismatch is an error.
    (should-error (make-column "x" (vector 1 2 3) :na-mask (vector 0 1)))))

(test naming/strings-only-symbols-rejected
  ;; D-NAMING (ROADMAP): names are strings only; the pre-1.0 lenient symbol
  ;; coercion is removed (no backwards compatibility required until 1.0.0).
  ;; A symbol or keyword as a column name must now error, at BOTH the
  ;; coercion site (coerce-name / make-column) and the lookup site
  ;; (df-column). A string still round-trips unchanged (idempotent).
  (should-error (cl-dataframe::coerce-name 'group))
  (should-error (cl-dataframe::coerce-name :group))
  (should-error (make-column 'x '(1 2 3)))
  (let ((df (iris-frame)))
    (should-error (df-column df 'name))
    (should-error (df-column df :name)))
  ;; Idempotence for strings is preserved.
  (is (equal "NAME" (cl-dataframe::coerce-name "NAME")))
  ;; The exported accessor is df-row now (M6), not row.
  (is (equal '("a" 1 10.0d0) (df-row (iris-frame) 0))))

;;; --------------------------------------------------------------------------
;;; CLOS verbs: extensibility (Epic F, F5)
;;;
;;; The 13 public verbs are generic functions. A user-defined subclass of
;;; data-frame may add its own method on a verb — the extension point the
;;; epic exists to provide. The marker column makes the dispatch observable:
;;; if the subclass method is used, the output has a SUBCLASS column; the
;;; default method would not.

(defclass subclass-marker-frame (data-frame) ())

(defmethod select ((df subclass-marker-frame) &rest names)
  (let ((out (make-data-frame
              (mapcar #'(lambda (nm) (df-column df nm)) names))))
    (add-column out "SUBCLASS" #'(lambda (i) "marker"))))

(test extensibility/subclass-adds-method
  (let* ((base (iris-frame))
         (df (make-instance 'subclass-marker-frame)))
    ;; Slot names are not exported; qualify them (the tests already reach
    ;; into internals with the cl-dataframe:: prefix).
    (setf (slot-value df 'cl-dataframe::columns) (df-columns base)
          (slot-value df 'cl-dataframe::names) (df-names base))
    (let ((out (select df "HEIGHT")))
      ;; Dispatch went to the subclass method: the marker column is present.
      (is (equal '("HEIGHT" "SUBCLASS") (df-names out)))
      (is (equal "marker" (col-ref (df-column out "SUBCLASS") 0)))
      ;; The selected column survives.
      (is (equal 10.0d0 (col-ref (df-column out "HEIGHT") 0))))))
