"""Run independent checks at the same time, one for each processor.

A check is a function without arguments that raises when it fails: SystemExit
with a message, or an AssertionError. Checks that run together must not write
the same files, and a check that measures time or memory must run alone.

`python3 scripts/lib/parallel_checks.py --self-test` tests it.
"""

from __future__ import annotations

import os
import sys
import traceback
from concurrent.futures import ThreadPoolExecutor
from typing import Callable, Sequence, TypeVar

Result = TypeVar("Result")


def run_checks(checks: Sequence[Callable[[], Result]]) -> list[Result]:
    """Run every check, also after one fails, and return the results in the order of the checks.

    When checks fail, print each failure in that order and raise SystemExit.
    """
    with ThreadPoolExecutor(os.cpu_count() or 1) as pool:
        futures = [pool.submit(check) for check in checks]
    failures = [error for error in (future.exception() for future in futures) if error is not None]
    if failures:
        for error in failures:
            # The message of a SystemExit says what failed; any other exception needs its place too.
            text = str(error) if isinstance(error, SystemExit) else "".join(traceback.format_exception(type(error), error, error.__traceback__))
            print(text.rstrip("\n"), file=sys.stderr)
        raise SystemExit(f"{len(failures)} of {len(checks)} checks that ran together failed")
    return [future.result() for future in futures]


def self_test() -> None:
    import contextlib
    import io

    def refuse(message: str) -> None:
        raise SystemExit(message)

    def wrong() -> None:
        assert 1 == 2, "one is not two"

    ran: list[int] = []
    assert run_checks([lambda number=number: number for number in range(50)]) == list(range(50))
    assert run_checks([]) == []
    printed = io.StringIO()
    outcome = None
    with contextlib.redirect_stderr(printed):
        try:
            run_checks([lambda: refuse("first"), wrong, lambda: ran.append(1), lambda: refuse("last")])
        except SystemExit as error:
            outcome = str(error)
    lines = printed.getvalue().splitlines()
    assert outcome == "3 of 4 checks that ran together failed", outcome
    assert lines[0] == "first" and "AssertionError: one is not two" in lines and lines[-1] == "last", lines
    assert ran == [1], "a check after a failed one did not run"
    print("parallel_checks self-test passed")


if __name__ == "__main__":
    if sys.argv[1:] != ["--self-test"]:
        raise SystemExit("usage: parallel_checks.py --self-test")
    self_test()
