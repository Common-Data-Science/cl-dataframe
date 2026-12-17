Work towards a basic dataframe in CL.  

supported with Qwen and Inkling-mini doing a local job as a junior dev programmer.  

Review by AJR.

## Extensibility (Epic F)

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
