;;;; src/package.lisp
;;;;
;;;; Package definition for cl-dataframe. A data frame is a list of
;;;; equal-length typed columns, in the manner of R data frames.

(defpackage #:cl-dataframe
  (:nicknames #:cdf)
  (:use #:cl)
  (:export
   ;; Type specifications and typed vectors (src/types.lisp)
   #:typed-vector #:tv-data #:tv-type #:tv-length
   #:tv-make #:tv-coerce
   #:infer-type #:coerce-value #:type-element-type #:type-from-element-type
   #:*all-types*

   ;; Columns (src/column.lisp)
   #:column #:make-column
   #:col-name #:col-type #:col-length #:col-data
   #:col-ref #:col-null-p
   #:col-set!
   #:*na*

   ;; Data frames (src/dataframe.lisp)
   #:data-frame #:make-data-frame
   #:df-names #:df-columns #:df-column #:df-column-p
   #:df-row-count #:df-shape #:df-names-as-list
   #:df-row

   ;; Verbs / operations (src/verbs.lisp)
   #:select #:drop-columns #:rename-columns #:add-column #:mutate
   #:filter #:slice #:head #:tail #:rbind #:cbind
   #:group-by #:aggregate
   #:grouping-keys #:grouping-df #:grouping-groups
   #:as-list-of-lists #:from-list-of-lists
   #:column-length-mismatch #:unknown-column
   #:column-index-out-of-range

   ;; Printing (src/print.lisp)
   #:print-data-frame))

(in-package #:cl-dataframe)
