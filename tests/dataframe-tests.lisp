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
   '(:name :group :height)))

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
;;; Columns and NA handling
;;;

(test column/basic
  (let ((c (make-column :x '(1 2 3))))
    (is (equal  :x (col-name c)))
    (is (equal  :fixnum (col-type c)))
    (is (equal  3 (col-length c)))
    (is (equal  1 (col-ref c 0)))
    (is (equal  3 (col-ref c 2)))))

(test column/na-from-nil
  (let ((c (make-column :x '(1 nil 3))))
    (is (equal  nil (col-null-p c 0)))
    (is (equal  t   (col-null-p c 1)))
    (is (equal  nil (col-ref c 1)))
    (is (equal  3   (col-length c)))))

(test column/na-marker
  (let ((c (make-column :x (list 1 *na* 3))))
    (is (equal  t (col-null-p c 1)))
    (is (equal  1 (col-ref c 0)))))

(test column/setf
  (let ((c (make-column :x '(1 2 3))))
    (setf (col-ref c 1) 99)
    (is (equal  99 (col-ref c 1)))))

(test column/setf-creates-mask
  (let ((c (make-column :x '(1 2 3))))
    (setf (col-ref c 0) nil)
    (is (equal  t (col-null-p c 0)))))

(test column/explicit-type
  (let ((c (make-column :x '(1 2 3) :type :double-float)))
    (is (equal  :double-float (col-type c)))
    (is (equal  3.0d0 (col-ref c 2)))))

(test column/boolean
  (let ((c (make-column :flag '(t nil t))))
    (is (equal  :boolean (col-type c)))
    (is (equal  t (col-ref c 0)))
    (is (equal  nil (col-ref c 1)))))

(test column/string
  (let ((c (make-column :s '("aa" "bb"))))
    (is (equal  :string (col-type c)))
    (is (equal  "aa" (col-ref c 0)))))

;;; --------------------------------------------------------------------------
;;; Data frames
;;;

(test df/shape
  (let ((df (iris-frame)))
    (is (equal  5 (df-row-count df)))
    (is (equal  3 (second (df-shape df))))
    (is (equal  '(:name :group :height) (df-names df)))))

(test df/row
  (let ((df (iris-frame)))
    (is (equal  '("a" 1 10.0d0) (row df 0)))
    (is (equal  '("e" 3 50.0d0) (row df 4)))))

(test df/column-access
  (let ((df (iris-frame)))
    (is (equal  '(10.0d0 20.0d0 30.0d0 40.0d0 50.0d0)
		(coerce (col-data (df-column df :height)) 'list)))))

(test df/column-mismatch-errors
  (should-error
   (make-data-frame
    (list (make-column :a '(1 2 3))
          (make-column :b '(1 2)))
    'column-length-mismatch)))

(test df/unknown-column-errors
      (signals unknown-column
	       (df-column (iris-frame) :nope)))

  ;; (should-error
  ;;  (df-column (iris-frame) :nope)
  ;;  'unknown-column))

(test df/duplicate-names-error
  (should-error
   (make-data-frame
    (list (make-column :a '(1 2))
          (make-column :a '(3 4))))))

(test df/from-list-of-lists-auto-names
  (let ((df (from-list-of-lists (list '(1 2) '(3 4)))))
    (is (equal '("COL1" "COL2")
               (mapcar #'symbol-name (df-names df))))))

(test df/as-list-of-lists
  (let ((df (iris-frame)))
    (is (every #'equal '("a" "b" "c" "d" "e")
		(first (as-list-of-lists df))))))

;;; --------------------------------------------------------------------------
;;; Verbs: selection
;;;

(test select/single
  (let ((df (iris-frame)))
    (is (equal  '(:height) (df-names (select df :height))))))

(test select/reorder
  (let ((df (iris-frame)))
    (is (equal  '(:height :group :name)
		(df-names (select df :height :group :name))))))

(test drop-columns
  (let ((df (iris-frame)))
    (is (equal  '(:group :height)
		(df-names (drop-columns df :name))))))

(test rename
  (let ((df (iris-frame)))
    (is (equal  '(:label :group :height)
		(df-names (rename df :name :label)))))
  ;; Original frame untouched.
  (let ((df (iris-frame)))
    (rename df :name :label)
    (is (equal  '(:name :group :height) (df-names df)))))

;;; --------------------------------------------------------------------------
;;; Verbs: mutating / adding columns
;;;

(test add-column/function
  (let ((df (iris-frame)))
    (let ((out (add-column df :double
                           #'(lambda (i)
                               (* 2 (col-ref (df-column df :height) i))))))
      (is (equal  5 (df-row-count out)))
      (is (equal  20.0d0 (col-ref (df-column out :double) 0))))))

(test add-column/sequence
  (let ((df (iris-frame)))
    (let ((out (add-column df :label '("x" "y" "z" "w" "v"))))
      (is (equal  :label (find :label (df-names out))))
      (is (equal  "z" (col-ref (df-column out :label) 2))))))

(test mutate/replace
      (let* ((df (iris-frame))
	     (out (mutate df
			  :height #'(lambda (i)
				      (col-ref (df-column df :height) i)))))
	(is (equal  50.0d0 (col-ref (df-column out :height) 4)))))

(test mutate/add-and-replace
  (let ((df (iris-frame)))
    (let ((out (mutate df
                       :sq #'(lambda (i)
                               (let ((h (col-ref (df-column df :height) i)))
                                 (* h h)))
                       :group #'(lambda (i)
                                  (1+ (col-ref (df-column df :group) i))))))
      (is (equal  100.0d0 (col-ref (df-column out :sq) 0)))
      (is (equal  2 (col-ref (df-column out :group) 0)))
      ;; Original untouched.
      (is (equal  1 (col-ref (df-column df :group) 0))))))

;;; --------------------------------------------------------------------------
;;; Verbs: row selection
;;;

(test slice
  (let ((df (iris-frame)))
    (let ((out (slice df 1 3)))
      (is (equal  2 (df-row-count out)))
      (is (equal  "b" (first (row out 0))))
      (is (equal  "d" (first (row out 1)))))))

(test head
  (let ((df (iris-frame)))
    (is (equal  3 (df-row-count (head df 3))))))

(test tail
  (let ((df (iris-frame)))
    (is (equal  "d" (first (row (tail df 2) 0))))
    (is (equal  "e" (first (row (tail df 2) 1))))))

(test filter/predicate
  (let ((df (iris-frame)))
    (let ((out (filter df #'(lambda (r) (> (third r) 25.0d0)))))
      (is (equal  '(30.0d0 40.0d0 50.0d0)
		  (coerce (col-data (df-column out :height)) 'list)))
      (is (equal  3 (df-row-count out))))))

(test filter/boolean-mask
  (let ((df (iris-frame)))
    (let ((out (filter df (list t nil t nil t))))
      (is (equal  3 (df-row-count out)))
      (is (equal  '("a" "c" "e")
		  (coerce (col-data (df-column out :name)) 'list))))))

;;; -------------------------------------------------------------------
;;; Stacking
;;;

(test rbind
  (let* ((df1 (from-list-of-lists (list '(1 2)) '(:a)))
         (df2 (from-list-of-lists (list '(3 4)) '(:a))))
    (let ((out (rbind df1 df2)))
      (is (equal  4 (df-row-count out)))
      (is (equal  '(1 2 3 4) (coerce (col-data (df-column out :a)) 'list))))))

(test cbind
  (let* ((df (iris-frame))
         (orig-cols (df-columns df)))
    (let ((out (cbind df (make-column :one '(1 1 1 1 1)))))
      ;; Result shape.
      (is (equal  4 (length (df-columns out))))
      (is (equal  :one (find :one (df-names out))))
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
         (g (group-by df :group)))
    (is (equal  3 (length (grouping-groups g))))
    (is (equal  2 (length (cdr (first (grouping-groups g))))))))

#+NIL(test aggregate/mean
  (let* ((df (iris-frame))
         (out (aggregate df :group :fun :mean)))
    (is (equal  '(group height-mean) (df-names out)))
    ;; Group 1: (10,20)/2 = 15.0
    (is (equal  15.0d0 (col-ref (df-column out :height-mean) 0)))
    ;; Group 2: (30,40)/2 = 35.0
    (is (equal  35.0d0 (col-ref (df-column out :height-mean) 1)))
    ;; Group 3: 50.0
    (is (equal  50.0d0 (col-ref (df-column out :height-mean) 2)))))

#+NIL(test aggregate/sum-and-count
  (let* ((df (iris-frame))
         (out (aggregate df :group
                         :fun (make-hash-table :test 'equal)
                         :columns '(height))))
    ;; No per-column fun given; default :mean.
    (is (equal  3 (df-row-count out)))))

#+NIL(test aggregate/sum
  (let* ((df (iris-frame))
         (out (aggregate df :group :fun :sum)))
    (is (equal  30.0d0 (col-ref (df-column out :height-sum) 0)))
    (is (equal  70.0d0 (col-ref (df-column out :height-sum) 1)))))

#+NIL(test aggregate/custom-function
  (let* ((df (iris-frame))
         (out (aggregate df :group :fun #'(lambda (xs)
                                            (apply #'- xs 0)))))
    ;; group-mean replaced by a custom fn: sum of heights.
    (is (equal  30.0d0 (col-ref (df-column out (intern "HEIGHT-FN")) 0)))))

;;; --------------------------------------------------------------------------
;;; NA propagation through verbs
;;;

(test na-preserved-through-slice
  (let* ((df (from-list-of-lists
              (list '(1 nil 3) '(4 5 6))
              '(:x :y)))
         (out (slice df 1 2)))
    (is (equal  t (col-null-p (df-column out :x) 0)))
    (is (equal  3 (col-ref (df-column out :x) 1)))))

#+NIL(test aggregate/ignores-na
  (let* ((df (from-list-of-lists
              (list '(1 1 2 2) (list 10.0d0 *na* 30.0d0 40.0d0))
              '(:g :v)))
         (out (aggregate df :g :fun :mean)))
    ;; Group 1: only 10.0d0 is present -> 10.0
    (is (equal  10.0d0 (col-ref (df-column out :v-mean) 0)))
    ;; Group 2: (30+40)/2 = 35.0
    (is (equal  35.0d0 (col-ref (df-column out :v-mean) 1)))))

