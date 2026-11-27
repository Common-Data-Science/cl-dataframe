#!/usr/bin/env python3
"""Parse FiveAM progress output (the "Running test NAME .fX" stream) and
report assertion counts and the list of errored/failed tests.

Usage:
    sbcl --non-interactive --load tests/run.lisp | python3 tests/fiveam-progress.py
    python3 tests/fiveam-progress.py /tmp/full.txt
    python3 tests/fiveam-progress.py --ci   # exit non-zero if any fail/error

By default the process exits 0 regardless of results (pure report). Pass --ci to
make the exit status reflect the outcome (1 if any failed or errored
assertions), which is useful in a Makefile / CI.

Each "Running test" line carries a run of markers:
    . = passed      f = failed      X = errored
The same test line may be re-emitted as its subtests resolve, so the LAST
occurrence of each test name wins.
"""

import re
import sys

LINE = re.compile(r"Running test (\S+) ([.fX]+)")


def parse(text):
    """Return (passed, failed, errored, errored_tests, failed_tests)."""
    passed = failed = errored = 0
    last = {}  # name -> most recent marker string
    for line in text.splitlines():
        m = LINE.search(line)
        if not m:
            continue
        name, marks = m.group(1), m.group(2)
        last[name] = marks
    errored_tests = []
    failed_tests = []
    for name, marks in last.items():
        for ch in marks:
            if ch == ".":
                passed += 1
            elif ch == "f":
                failed += 1
            elif ch == "X":
                errored += 1
        if "X" in marks:
            errored_tests.append(name)
        elif "f" in marks:
            failed_tests.append(name)
    return passed, failed, errored, errored_tests, failed_tests


def main(argv):
    ci = "--ci" in argv
    args = [a for a in argv if not a.startswith("--")]
    if args:
        with open(args[0]) as fh:
            text = fh.read()
    else:
        text = sys.stdin.read()

    passed, failed, errored, er_list, fl_list = parse(text)
    total = passed + failed + errored
    print("passed assertions :", passed)
    print("failed assertions :", failed, "   errored assertions:", errored)
    if total:
        pct = 100.0 * passed / total
        print("pass rate         : %d/%d (%.0f%%)" % (passed, total, pct))
    print()
    print("ERRORED [X] tests:")
    for t in er_list:
        print("    ", t)
    print("FAILED  [f] tests:")
    for t in fl_list:
        print("    ", t)

    if ci and (failed or errored):
        sys.exit(1)


if __name__ == "__main__":
    main(sys.argv[1:])
