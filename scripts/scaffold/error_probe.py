"""Does a WordPressHx plugin leave PHP error handling to WordPress?

A WordPress lane installs two test-only files: the must-use plugin
error-probe-mu-plugin.php, an ordinary PHP plugin that raises an
E_USER_WARNING, an E_USER_NOTICE and an undefined-array-key warning, and its
driver error-probe-wordpress.php. `run` loads WordPress four times, with
WP_DEBUG off and on, each with the site's active plugins and with none. In
each request the driver runs the lane's steps: plugin code reached through a
hook, a REST route, an option update or block rendering, one after another.
After each step the must-use plugin raises its three errors.

`check` requires the same error handling in every step, with and without the
plugins, and exactly what WordPress 7.0 and the pinned PHP 8.4 image document:

- error_reporting() stays at the level wp_debug_mode() set
  (wp-includes/load.php): E_ALL with WP_DEBUG; otherwise E_CORE_ERROR |
  E_CORE_WARNING | E_COMPILE_ERROR | E_ERROR | E_WARNING | E_PARSE |
  E_USER_ERROR | E_USER_WARNING | E_RECOVERABLE_ERROR.
- No error handler is installed: WordPress core installs none.
- Each raised error lets the code continue, and PHP's standard handler
  reports it. The image's error-logging.ini sets log_errors=On, so every
  error that error_reporting() includes is logged. The notice is outside the
  level without WP_DEBUG, so it is not logged then. WP_DEBUG_DISPLAY
  (default true) turns display_errors on with WP_DEBUG; the image's ini
  turns it off otherwise.

Stock Haxe's Boot, when nothing stops it, sets error_reporting(E_ALL &
~E_DEPRECATED) and installs a handler that throws ErrorException for every
reported error (wordpresshx-khj.1.43). Each item above fails then.
"""

from __future__ import annotations

import json
import subprocess
from collections.abc import Callable
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MU_PLUGIN = ROOT / "scripts/scaffold/error-probe-mu-plugin.php"
DRIVER = ROOT / "scripts/scaffold/error-probe-wordpress.php"
MU_PLUGIN_DIRECTORY = "/var/www/html/wp-content/mu-plugins"
MU_PLUGIN_FILE = "wordpresshx-error-probe.php"
DRIVER_TARGET = "/opt/wordpresshx/error-probe-wordpress.php"

# The levels wp_debug_mode() sets. PHP 8.4's E_ALL is 30719: it no longer
# includes E_STRICT (2048). Without WP_DEBUG: E_CORE_ERROR 16, E_CORE_WARNING
# 32, E_COMPILE_ERROR 64, E_ERROR 1, E_WARNING 2, E_PARSE 4, E_USER_ERROR 256,
# E_USER_WARNING 512, E_RECOVERABLE_ERROR 4096.
LEVEL = {True: 30719, False: 16 | 32 | 64 | 1 | 2 | 4 | 256 | 512 | 4096}
RAISED = {"user-warning": "continued", "user-notice": "continued", "undefined-key": "continued"}

# (WP_DEBUG, plugins active) for the four requests.
CASES = ((False, False), (False, True), (True, False), (True, True))


def install(compose: list[str], service: str) -> None:
    """Copy the must-use plugin and the driver into the WordPress container of `compose`."""
    for command in (
        [*compose, "exec", "--no-TTY", service, "mkdir", "-p", MU_PLUGIN_DIRECTORY],
        [*compose, "cp", str(MU_PLUGIN), f"{service}:{MU_PLUGIN_DIRECTORY}/{MU_PLUGIN_FILE}"],
        [*compose, "cp", str(DRIVER), f"{service}:{DRIVER_TARGET}"],
    ):
        subprocess.run(command, check=True, capture_output=True, text=True)


def run(compose: list[str], service: str, plan: dict[str, object]) -> dict[tuple[bool, bool], dict[str, object]]:
    """The driver's report for each case. WP_DEBUG follows WORDPRESS_DEBUG, which the image's wp-config.php reads."""
    results: dict[tuple[bool, bool], dict[str, object]] = {}
    for debug, plugins in CASES:
        completed = subprocess.run(
            [
                *compose,
                "exec",
                "--no-TTY",
                "--env",
                "WORDPRESSHX_ERROR_PROBE=1",
                "--env",
                f"WORDPRESSHX_ERROR_PROBE_NO_PLUGINS={'' if plugins else '1'}",
                "--env",
                f"WORDPRESS_DEBUG={'1' if debug else ''}",
                service,
                "php",
                DRIVER_TARGET,
                json.dumps(plan),
            ],
            check=False,
            capture_output=True,
            text=True,
        )
        if completed.returncode != 0:
            raise SystemExit(
                f"error probe failed with WP_DEBUG {debug} and plugins {'active' if plugins else 'inactive'}: "
                f"exit {completed.returncode}\n{completed.stdout[-2000:]}\n{completed.stderr[-2000:]}"
            )
        results[(debug, plugins)] = json.loads(completed.stdout.splitlines()[-1])
    return results


def probe_errors(label: str, debug: bool) -> list[str]:
    """What PHP reports for the probe's three errors after step `label`."""
    source = f"({MU_PLUGIN_FILE})"
    errors = [f"Warning: wordpresshx probe {label}: user warning {source}"]
    if debug:
        errors.append(f"Notice: wordpresshx probe {label}: user notice {source}")
    errors.append(f'Warning: Undefined array key "{label}" {source}')
    return errors


def check(
    results: dict[tuple[bool, bool], dict[str, object]],
    plan: dict[str, object],
    active_plugins: list[str],
    expected: Callable[[str, bool, bool], tuple[object, list[str]]],
) -> dict[str, object]:
    """Compare every step with the documented behavior.

    `expected(label, debug, plugins)` gives the step's result and the errors
    the step itself reports before the probe raises its own, as
    "<Type>: <message> (<file>)". Every private runtime in `plan`'s
    bootClasses must have booted in each step with the plugins and in none
    without them, so the check cannot pass without running Haxe code.
    """
    boot_classes = plan["bootClasses"]
    failures: list[str] = []
    first_difference = ""
    for (debug, plugins), report in results.items():
        case = f"WP_DEBUG {'on' if debug else 'off'}, plugins {'active' if plugins else 'inactive'}"
        if report.get("wordpressVersion") != "7.0" or report.get("wpDebug") is not debug:
            raise SystemExit(f"error probe ran in an unexpected WordPress ({case}): {report!r}")
        if report.get("activePlugins") != (active_plugins if plugins else []):
            raise SystemExit(f"error probe saw other active plugins ({case}): {report.get('activePlugins')!r}")
        if report.get("levelAtLoad") != LEVEL[debug]:
            raise SystemExit(f"WordPress set error_reporting {report.get('levelAtLoad')!r}, not {LEVEL[debug]} ({case})")
        for step in plan["steps"]:
            label = step["label"]
            result, step_errors = expected(label, debug, plugins)
            errors = [*step_errors, *probe_errors(label, debug)]
            want = {
                "booted": {boot_class: plugins for boot_class in boot_classes},
                "displayed": errors if debug else [],
                "handler": None,
                "level": LEVEL[debug],
                "logged": errors,
                "raised": RAISED,
                "result": result,
                "threw": None,
            }
            got = report["steps"][label]
            if got != want:
                differences = {key: {"expected": want[key], "observed": got.get(key)} for key in want if got.get(key) != want[key]}
                failures.append(f"step {label} ({case}): {', '.join(sorted(differences))} differ; error_reporting {got.get('level')!r}")
                if not first_difference:
                    first_difference = f"step {label} ({case}):\n" + json.dumps(differences, indent=2, sort_keys=True)
    if failures:
        raise SystemExit(
            "error handling differs from WordPress's:\n" + "\n".join(failures) + "\nFirst difference, " + first_difference
        )
    return {
        "cases": len(results),
        "levels": {"wpDebugOff": LEVEL[False], "wpDebugOn": LEVEL[True]},
        "steps": [step["label"] for step in plan["steps"]],
        "outcome": "passed",
    }
