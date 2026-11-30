;;;; src/types.lisp
;;;;
;;;; Type specifications and the "typed vector": a CL vector with a declared
;;;; element type plus a length. This is the storage primitive that a column
;;;; is built from. R columns are homogeneous; here homogeneity is enforced
;;;; by the Common Lisp element type.

(in-package #:cl-dataframe)

;;; --------------------------------------------------------------------------
;;; Type specifications
;;;
;;; A TYPE-SPEC is one of the keywords below. Each maps to a Common Lisp
;;; array element type used to build the underlying vector.

(defparameter *all-types*
  '(:object :string :char :boolean :fixnum :integer
    :single-float :double-float :float)
  "The set of recognised type specifications. :float is an alias of
:double-float (CL's default floating point type).")

;;; Keyword -> Common Lisp array element type.
(defparameter *type-element-types*
  (let ((tbl (make-hash-table :test 'equal)))
    (dolist (pair
             '((:object t)
               (:string string)
               (:char character)
               (:boolean (member t nil))
               (:fixnum fixnum)
               (:integer integer)
               (:single-float single-float)
               (:double-float double-float)
               (:float double-float)))
      (setf (gethash (car pair) tbl) (cadr pair)))
    tbl)
  "Map from a TYPE-SPEC keyword to its array element type.")

;;; Reverse map: element type -> keyword (used for inference).
(defparameter *element-type-to-spec*
  (let ((tbl (make-hash-table :test 'equal)))
    (dolist (pair
             '((t :object)
               (string :string)
               (character :char)
               ((member t nil) :boolean)
               (fixnum :fixnum)
               (integer :integer)
               (single-float :single-float)
               (double-float :double-float)))
      (setf (gethash (car pair) tbl) (cadr pair)))
    tbl)
  "Map from a Common Lisp element type to its TYPE-SPEC keyword.")

(defun type-element-type (spec)
  "Return the array element type for type-spec SPEC."
  (or (gethash spec *type-element-types*)
      (error "Unknown type specification: ~A" spec)))

(defun type-specp (spec)
  "True when SPEC is a recognised type specification."
  (member spec *all-types* :test 'equal))

(defun type-from-element-type (etype)
  "Return the type-spec for a Common Lisp element type ETYPE, or :object if
unknown. The lookup table is keyed by raw element types (t, string,
character, (member t nil), fixnum, integer, single-float, double-float), so
ETYPE is looked up directly. (The original code normalised non-atom element
types through etype-spec, which is not available in this build.)"
  (let* ((spec (gethash etype *element-type-to-spec*)))
    (or spec
        (and (consp etype) (type-specp etype))
        (and (eq etype 't) :object)
        :object)))

;;; --------------------------------------------------------------------------
;;; Typed vector
;;;
;;; A TYPED-VECTOR is a CL vector (the data) plus its declared element type.
;;; It does NOT track nulls on its own; null handling lives on the column,
;;; where a mask vector records which positions are "NA" (R-style missing).

(defstruct typed-vector
  (data #())
  (element-type t))

;;; Portable character / single-float predicates. The non-standard predicates
;;; `charp` and `single-float-p` are not available in every implementation,
;;; so we build them from the standard `typep`.

(defun is-char (x)
  (typep x 'character))

(defun is-single-float (x)
  (and (floatp x) (typep x 'single-float)))

;;; This build rejects keyword initargs on structure instances and does not
;;; accept defstruct slot options, so we build each struct with a no-arg
;;; make-instance followed by setf on slot-value. This file's typed-vector
;;; gets its own helper; the other structs get theirs in their own files.

(defun %make-typed-vector (data element-type)
  "Build a typed vector holding DATA with the given ELEMENT-TYPE. No-arg
make-instance plus setf on slot-value, as above."
  (let ((tv (make-instance 'typed-vector)))
    (setf (slot-value tv 'data) data
          (slot-value tv 'element-type) element-type)
    tv))

(defun %resolve-element-type (type)
  "Return the array element type denoted by TYPE. TYPE may be a type-spec
keyword (:object :string :char :boolean :fixnum :integer :single-float
:double-float, with :float an alias for :double-float), resolved via
type-element-type, or a raw array element type (e.g. t, 'double-float,
'(member t nil)), which is returned unchanged. This lets the typed-vector
constructors accept the same type-spec keyword the public API's :type
arguments use, while still tolerating a raw element type."
  (if (type-specp type)
      (type-element-type type)
      type))

(defun tv-make (type size initial-element)
  "Return a typed vector of the given TYPE, SIZE and INITIAL-ELEMENT; all
three are REQUIRED (there are no defaults). TYPE is a type-spec keyword
(e.g. :double-float, :object, :boolean) — matching the :type argument of the
public API — or a raw array element type (e.g. t, 'double-float,
'(member t nil)); a spec keyword is resolved via type-element-type, a raw
type is used as-is. SIZE is the element count (0 for an empty vector).
INITIAL-ELEMENT is the value every slot is filled with, so it must ALWAYS be
supplied: make-array coerces it to the element type, and an absent/nil
default is valid only for the :object element type (t) — it would error for
every other type. An empty vector is therefore (tv-make :object 0 nil)."
  (let* ((elem (%resolve-element-type type))
         (v (make-array size :element-type elem
                        :initial-element initial-element
                        :adjustable nil)))
    (%make-typed-vector v elem)))

(defun tv-data (tv)
  "Return the underlying vector of a typed vector."
  (typed-vector-data tv))

(defun tv-type (tv)
  "Return the declared element type of a typed vector."
  (typed-vector-element-type tv))

(defun tv-length (tv)
  "Return the length (number of elements) of the underlying vector of typed
vector TV. Equivalent to (length (tv-data TV))."
  (length (tv-data tv)))

;;; --------------------------------------------------------------------------
;;; Usage
;;;
;;; A typed vector is the storage primitive a column is built from. Typical
;;; lifecycle:
;;;
;;;   1. Build one at the right element type and size. tv-make takes three
;;;      REQUIRED arguments — TYPE, SIZE and INITIAL-ELEMENT (there are no
;;;      defaults). TYPE is a type-spec keyword (preferred, matching the public
;;;      API's :type) or a raw array element type; SIZE is the element count
;;;      (0 for an empty vector); INITIAL-ELEMENT fills every slot:
;;;        (tv-make :double-float 3 0.0d0)   ; spec keyword (recommended)
;;;        (tv-make 'double-float 3 0.0d0)   ; raw element type (also works)
;;;        (tv-make :object     0 nil)       ; empty vector (size 0)
;;;      INITIAL-ELEMENT must always be given: make-array coerces it to the
;;;      element type, and a nil default is valid only for the :object (t)
;;;      type, so it would error for every other type.
;;;
;;;   2. Inspect it with the accessors:
;;;        (tv-data tv)   -> the underlying CL vector
;;;        (tv-type tv)   -> the declared element type
;;;        (tv-length tv) -> the number of elements
;;;
;;;   3. Materialise a homogeneous vector at a new type, leaving TV untouched:
;;;        (tv-coerce tv :fixnum)   -> a fresh :fixnum typed vector, every
;;;                                     element coerced (see tv-coerce below).
;;;
;;; A typed vector does NOT track nulls: NA handling lives on the column, via
;;; an NA mask (see column.lisp / *na*). tv-coerce therefore operates only on
;;; stored values and knows nothing about NA.
;;;
;;; --------------------------------------------------------------------------
;;; Coercion of a single value to an element type
;;;
;;; Used when materialising a column. Values are coerced eagerly so the
;;; stored vector is homogeneous.

(defun coerce-to-char (v)
  "Coerce V to a single character. V may already be a character, or be a
(one-or-more character) string, of which the first character is taken."
  (if (is-char v)
      v
      (if (stringp v)
          (char v 0)
          (error "Cannot coerce ~A to a character" v))))

(defun coerce-value (value etype)
  "Coerce VALUE to the array element type ETYPE. NIL/NaN are handled by the
caller; this function assumes VALUE is a present value. ETYPE is a type
specifier (e.g. 'string, 'double-float, or the list '(member t nil) for
booleans), so we dispatch on the NAME, not on the runtime type of ETYPE; the
catch-all (t) case must be last."
  (cond
    ((eq etype 'string)
     (if (stringp value) value (princ-to-string value)))
    ((eq etype 'character)
     (coerce-to-char value))
    ((and (consp etype) (eq (car etype) 'member))
     ;; Boolean element type (the specifier '(member t nil)).
     (if (or (eq value t) (eq value nil))
         value
         (if (and (numberp value) (zerop value)) nil t)))
    ((eq etype 'fixnum)
     (the fixnum (round value)))
    ((eq etype 'integer)
     (the integer (round value)))
    ((eq etype 'single-float)
     (coerce value 'single-float))
    ((eq etype 'double-float)
     (coerce value 'double-float))
    (t value)))

(defun coerce-value-to-spec (value spec)
  "Coerce VALUE to the element type of type-spec SPEC."
  (coerce-value value (type-element-type spec)))

;;; --------------------------------------------------------------------------
;;; Coercion of a whole typed vector
;;;
;;; tv-coerce is the vector-level analogue of coerce-value / coerce-value-to-spec:
;;; it coerces every element of a typed vector to a target type, returning a
;;; fresh typed vector and leaving the source untouched (copy-on-modify).

(defun tv-coerce (tv target)
  "Return a NEW typed vector whose elements are TV's elements coerced to
TARGET, leaving TV and its underlying vector untouched (copy-on-modify).

TARGET is a type-spec keyword (:object :string :char :boolean :fixnum
:integer :single-float :double-float, with :float an alias for :double-float);
this matches the :type argument of make-column / add-column / mutate, so the
family stays consistent. The target's array element type is resolved via
type-element-type. Each element is coerced individually with
coerce-value-to-spec, so the result vector is homogeneous under the target's
element type.

NA handling: a typed vector does not track nulls (that lives on the column,
with an NA mask), so this function operates on stored values only and knows
nothing about NA. Coerce a column's data through tv-coerce only when that
column has no NAs, or supply NA-free values.

Example:
  (let ((v (tv-make :double-float 3 0.0d0)))
    (tv-coerce v :fixnum))   ; a :fixnum typed vector"
  (let* ((elem (type-element-type target))
         (len (tv-length tv))
         (out (make-array len :element-type elem :adjustable nil))
         (src (tv-data tv)))
    (dotimes (i len)
      (setf (aref out i)
            (coerce-value-to-spec (aref src i) target)))
    (%make-typed-vector out elem)))

;;; --------------------------------------------------------------------------
;;; Type inference
;;;
;;; Inspect a sequence and return the most specific type-spec that all
;;; non-null elements satisfy. NIL (used as an NA marker here) is ignored.

(defun infer-type (sequence)
  "Return the most specific type-spec fitting the non-nil elements of
SEQUENCE. An empty or all-nil sequence yields :object. NIL is treated as an
NA marker and ignored."
  (let ((any-float nil) (any-single nil) (any-double nil)
        (any-integer nil) (any-fixnum nil) (any-char nil) (any-string nil)
        (any-boolean nil) (any-object nil))
    (dolist (x (if (vectorp sequence)
                  (coerce sequence 'list)
                  sequence))
      (unless (null x)
        (cond
          ((floatp x)
           (setf any-float t)
           (if (typep x 'single-float)
               (setf any-single t)
               (setf any-double t)))
          ((integerp x)
           (setf any-integer t)
           (when (and (<= most-negative-fixnum x)
                      (<= x most-positive-fixnum))
             (setf any-fixnum t)))
          ((is-char x) (setf any-char t))
          ((stringp x) (setf any-string t))
          ((or (eq x t) (eq x nil)) (setf any-boolean t))
          (t (setf any-object t)))))
    ;; Precedence: a value widening to a less specific type beats a narrower
    ;; one. Objects widen everything; floats beat integers; single floats
    ;; narrow only when every float in the column is single-precision.
    (cond
      (any-object :object)
      (any-string  :string)
      (any-char    :char)
      (any-float   (if (and any-single (not any-double))
                       :single-float
                       :double-float))
      (any-fixnum  :fixnum)
      (any-integer :integer)
      (any-boolean :boolean)
      (t           :object))))
