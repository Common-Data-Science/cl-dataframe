


# Dataframes for Common Data Science

The point of a dataframe in Common Data Science is to "hold" the
dataset as given, along with metadata relevant to data matters such as
codes, data source, statistical properties, probabilistic properties,
and similar metadata which is useful for ensuring appropriate
application of data science tools and methods.  It is not intended to
be the source from which computations or displays "direct from source"
happen.  Rather, it has the actual numbers, knowledge of the
particular coding or data structure most appropriate to hold the
numbers (int, bigint, double, quad, fixnum, string, ... ) or coding
metadata (if coded 1 and 0 originally, what do they actually mean and
how were they obtained?), licenses and intended direct use and
corresponding legal basis for processing, owners, stewards, and
role-inhabitants along with contact information.

## Design/Implementation Team

supported with Qwen and Inkling-mini doing a local job as a junior dev programmer.  
Review by AJR.

## Extensibility (v0.3.0 and later, Epic F)

The 13 public verbs (`select`, `drop-columns`, `rename-columns`, `add-column`,
`mutate`, `filter`, `slice`, `head`, `tail`, `rbind`, `cbind`, `group-by`,
`aggregate`) are **generic functions** over the `data-frame` class. A user may
subclass `data-frame` and add methods on any of them — the extension point
the epic exists to provide:

```lisp
(defclass my-frame (data-frame) ())

(defmethod select ((df my-frame) &rest names)
  ;; custom dispatch for the subclass
  (make-data-frame (mapcar #'(lambda (nm) (df-column df nm)) names)))
```

The default methods are defined on the plain `data-frame` class; subclassing
does not require re-implementing the whole verb set — only the verbs you
want to customise. Public call syntax (`(select df "x")`) is unchanged, so
existing code keeps working. Internal helpers (`df-copy-column`,
`df-subset-rows`, `concatenate-columns`, `column-from-producer`,
`rbind-target-columns`) are plain functions and are not dispatch points.
