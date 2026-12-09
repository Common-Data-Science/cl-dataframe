# `tests/fiveam-progress.py`

A small parser for the **FiveAM** progress stream. FiveAM prints one
`Running test NAME .fX` line per test; the same line is re-emitted as its
assertions resolve, so a test's marker run (`.` passed, `f` failed, `X`
errored) grows over the run. This tool tallies the stream and reports counts
plus the lists of errored and failed tests — the view the team keeps using
instead of eyeballing the raw progress bar.

## Usage

```sh
# Pipe the live SBCL run through it
sbcl --non-interactive --load tests/run.lisp | python3 tests/fiveam-progress.py

# Read a saved capture
python3 tests/fiveam-progress.py /tmp/full.txt

# Direct invocation (the script is executable)
./tests/fiveam-progress.py /tmp/full.txt

# CI mode: exit non-zero if any assertion failed or errored
python3 tests/fiveam-progress.py --ci /tmp/full.txt
```

## Behaviour

- **Input:** FiveAM progress text, from a file argument or, with no argument,
  from **stdin**.
- **Parsing:** each line matching `Running test <NAME> <MARKS>` is recorded;
  because a test line can be emitted more than once, the **last** marker run
  per test name wins. Markers are then tallied:
  - `.` → passed assertion
  - `f` → failed assertion
  - `X` → errored assertion
- **Output (always):** (example of a green run — current suite is 134/134)
  ```
  passed assertions : 134
  failed assertions : 0    errored assertions: 0
  pass rate         : 134/134 (100%)

  ERRORED [X] tests:
  FAILED  [f] tests:
  ```
  A red run instead lists the failing tests, e.g.:
  ```
  passed assertions : 133
  failed assertions : 1    errored assertions: 0
  pass rate         : 133/134 (99%)

  ERRORED [X] tests:
  FAILED  [f] tests:
       GROUP-BY
  ```
- **Exit status:**
  - Default: **0** regardless of results (pure report, safe to read in a shell
    pipeline).
  - With `--ci`: **1** if any assertion failed or errored, else **0**. This is
    the flag to use inside a Makefile target or CI job so a red run aborts the
    build.

## Notes

- The script depends only on the Python 3 standard library (`re`, `sys`); no
  installation needed.
- It is intentionally implementation-agnostic: it parses the *text* of the
  progress stream, so it works identically whether the run came from SBCL,
  ECL, or any other Lisp that runs the FiveAM suite.
- A test that is both failed and errored is reported under **ERRORED** (the
  `X` takes precedence), since an error dominates the outcome.
