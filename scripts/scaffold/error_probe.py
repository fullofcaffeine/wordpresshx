"""Does a WordPressHx plugin leave PHP error handling and the multibyte encoding to WordPress?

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
- The multibyte internal encoding is UTF-8, the encoding that
  wp_set_internal_encoding() set from blog_charset, at plugins_loaded and
  after each step.

Stock Haxe's Boot, when nothing stops it, sets error_reporting(E_ALL &
~E_DEPRECATED) and installs a handler that throws ErrorException for every
reported error (wordpresshx-khj.1.43). Each item above fails then.

`check_requirements` runs the same steps where the private runtime cannot
run: on a site whose blog_charset is not UTF-8, and on a PHP without
mb_internal_encoding (wordpresshx-khj.1.44).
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


def run_case(
    compose: list[str],
    service: str,
    plan: dict[str, object],
    debug: bool,
    plugins: bool,
    php_options: tuple[str, ...] = (),
    admin: bool = False,
) -> tuple[dict[str, object], str]:
    """The driver's report and standard error for one request, a front-end request unless `admin`.

    WP_DEBUG follows WORDPRESS_DEBUG, which the image's wp-config.php reads.
    """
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
            f"WORDPRESSHX_ERROR_PROBE_ADMIN={'1' if admin else ''}",
            "--env",
            f"WORDPRESS_DEBUG={'1' if debug else ''}",
            service,
            "php",
            *php_options,
            DRIVER_TARGET,
            json.dumps(plan),
        ],
        check=False,
        capture_output=True,
        text=True,
    )
    if completed.returncode != 0:
        raise SystemExit(
            f"error probe failed with WP_DEBUG {debug} and plugins {'active' if plugins else 'inactive'}"
            f"{' and PHP options ' + ' '.join(option[:60] for option in php_options) if php_options else ''}: "
            f"exit {completed.returncode}\n{completed.stdout[-2000:]}\n{completed.stderr[-2000:]}"
        )
    return json.loads(completed.stdout.splitlines()[-1]), completed.stderr


def run(compose: list[str], service: str, plan: dict[str, object]) -> dict[tuple[bool, bool], dict[str, object]]:
    """The driver's report for each case."""
    return {(debug, plugins): run_case(compose, service, plan, debug, plugins)[0] for debug, plugins in CASES}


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
        if report.get("encodingAtPluginsLoaded") != "UTF-8":
            raise SystemExit(f"WordPress set the multibyte encoding {report.get('encodingAtPluginsLoaded')!r}, not UTF-8 ({case})")
        # Each active plugin's loader defines both constants and registers its class map.
        if report.get("defined") != {constant: plugins for constant in LOADER_CONSTANTS}:
            raise SystemExit(f"the private runtime loader constants differ ({case}): {report.get('defined')!r}")
        if len(plugin_autoloaders(report)) != (len(active_plugins) if plugins else 0):
            raise SystemExit(f"the private runtime class maps differ ({case}): {report.get('autoloaders')!r}")
        for step in plan["steps"]:
            label = step["label"]
            result, step_errors = expected(label, debug, plugins)
            errors = [*step_errors, *probe_errors(label, debug)]
            want = {
                "booted": {boot_class: plugins for boot_class in boot_classes},
                "diagnostics": [],
                "displayed": errors if debug else [],
                "encoding": "UTF-8",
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


# What a generated plugin says when its private runtime cannot run
# (wordpresshx-khj.1.44), written here by hand. The private runtime is stock
# Haxe PHP: its String methods call mbstring functions without an encoding,
# and its php.Boot sets mb_internal_encoding('UTF-8') when it loads. So the
# plugin starts it only when the mbstring functions exist and the site's
# charset is UTF-8, where that call changes nothing.
NOT_UTF8 = "{name} ({slug}) cannot run: it needs UTF-8 as the site encoding (the blog_charset option)."
NO_MBSTRING = "{name} ({slug}) cannot run: it needs the PHP mbstring extension."
OTHER_CHARSET = "ISO-8859-1"
# The process-wide constants that the private runtime loader defines.
LOADER_CONSTANTS = ("HAXE_CUSTOM_ERROR_HANDLER", "WORDPRESSHX_PRIVATE_POLYFILLS_V1_SHA256")


def plugin_autoloaders(report: dict[str, object]) -> list[str]:
    """The class map autoloaders in `report` that a plugin's includes/autoload.php registered."""
    return [name for name in report["autoloaders"] if name.startswith("closure in plugins/") and name.endswith("/includes/autoload.php")]


def wphx_lines(stderr: str, code: str) -> list[str]:
    """The messages after `code` in the PHP error log written to standard error."""
    return [line.split(code + " ", 1)[1] for line in stderr.splitlines() if code + " " in line]


def without_mbstring() -> tuple[str, ...]:
    """PHP options that make the PHP of the image look like a PHP without mbstring, for the plugins.

    The image compiles mbstring into PHP, so it cannot be left out. Since PHP
    8.0, a function named in disable_functions is not defined at all:
    function_exists() is false, and a call stops with "Call to undefined
    function", as without the extension. Only mb_internal_encoding is
    removed. It is the function that stock Haxe's Boot calls first and that
    the generated loader checks, and WordPress calls it only after
    function_exists() (wp_set_internal_encoding). Removing every mbstring
    function would stop WordPress itself: WordPress 7.0 picks its UTF-8
    functions with extension_loaded('mbstring'), which stays true, and then
    calls mb_check_encoding (wp-includes/utf8.php). packages/cli/README.md
    records the same check on a PHP built without mbstring.
    """
    return ("-d", "disable_functions=mb_internal_encoding")


def check_requirements(
    compose: list[str],
    service: str,
    plan: dict[str, object],
    plugins: list[dict[str, str]],
    expected: Callable[[str, bool, bool], tuple[object, list[str]]],
) -> dict[str, object]:
    """Where the private runtime cannot run, the plugins stay out of the request and say why.

    `plugins` gives each active plugin's "file", "name" and "slug", in the
    order WordPress loads them; `plan` and `expected` are those of `check`.
    Two sites, with WP_DEBUG off: one whose blog_charset is ISO-8859-1, and
    one whose PHP has no mb_internal_encoding() (`without_mbstring`). With
    the plugins active:

    - WordPress loads, and no private runtime boots. Without this fix, the
      first callback into Haxe changed the encoding to UTF-8 on the first
      site and stopped with "Call to undefined function
      mb_internal_encoding()" on the second.
    - Every step gives the same result and the same errors as with no plugin
      active, and the multibyte encoding stays the one WordPress set from
      blog_charset: ISO-8859-1, or none without mbstring.
    - The plugins define nothing: neither loader constant, and the same
      autoloaders as the same request without the plugins.
    - An administrator sees each plugin's message in an error notice
      (wp_admin_notice() markup, wp-includes/functions.php), once, on a site,
      a network and a user admin screen.
    - A front-end request logs nothing; an admin request logs WPHX5207 with
      each plugin's message.
    - Activating the first plugin stops with its message through wp_die(),
      logs it once, and the plugin stays inactive.

    Then the site is set back: blog_charset UTF-8 and the first plugin
    active again, which now succeeds. Last, with blog_charset deleted, the
    plugins start and `check` passes: wp_set_internal_encoding() sets UTF-8
    for a missing blog_charset too.
    """
    boot_classes = plan["bootClasses"]
    files = [plugin["file"] for plugin in plugins]
    first = files[0]
    load = {"label": "load", "entry": "load"}
    inert = {"bootClasses": boot_classes, "steps": [*plan["steps"], {"label": "notices", "entry": "notices"}]}
    admin = {"bootClasses": boot_classes, "steps": [load, {"label": "deactivate", "entry": "deactivate", "plugin": first}]}
    activate = {"label": "activate", "entry": "activate", "plugin": first}
    utf8 = {"label": "charset", "entry": "option", "name": "blog_charset", "value": "UTF-8"}
    sites = {
        "charset": (OTHER_CHARSET, NOT_UTF8, ()),
        "mbstring": (None, NO_MBSTRING, without_mbstring()),
    }
    not_booted = {boot_class: False for boot_class in boot_classes}
    failures: list[str] = []
    first_difference = ""

    def compare(where: str, got: object, want: object) -> None:
        nonlocal first_difference
        if got != want:
            failures.append(where)
            if not first_difference:
                first_difference = f"{where}:\n" + json.dumps({"expected": want, "observed": got}, indent=2, sort_keys=True)

    for site, (encoding, template, php_options) in sites.items():
        messages = [template.format(name=plugin["name"], slug=plugin["slug"]) for plugin in plugins]
        if site == "charset":
            other = {"label": "charset", "entry": "option", "name": "blog_charset", "value": OTHER_CHARSET}
            report, _ = run_case(compose, service, {"bootClasses": boot_classes, "steps": [other]}, False, True)
            compare(f"{site}: blog_charset", report["steps"]["charset"]["result"], OTHER_CHARSET)
        baseline, _ = run_case(compose, service, {"bootClasses": boot_classes, "steps": [load]}, False, False, php_options)
        try:
            report, stderr = run_case(compose, service, inert, False, True, php_options)
        except SystemExit as stopped:
            fatal = next((line for line in str(stopped).splitlines() if "Fatal error" in line), str(stopped).splitlines()[0])
            failures.append(f"{site}: WordPress did not load with the plugins active: {fatal}")
            first_difference = first_difference or f"{site}: {stopped}"
            continue
        if report.get("wordpressVersion") != "7.0" or report.get("wpDebug") is not False:
            raise SystemExit(f"requirement probe ran in an unexpected WordPress ({site}): {report!r}")
        compare(f"{site}: encoding WordPress set", report.get("encodingAtPluginsLoaded"), encoding)
        compare(f"{site}: active plugins", report.get("activePlugins"), files)
        compare(f"{site}: loader constants", report.get("defined"), {constant: False for constant in LOADER_CONSTANTS})
        compare(f"{site}: autoloaders, against the request without the plugins", report.get("autoloaders"), baseline.get("autoloaders"))
        for step in inert["steps"]:
            label = step["label"]
            if label == "notices":
                notices = "".join(f'<div class="notice notice-error"><p>{message}</p></div>' for message in messages)
                result = {"network": notices, "site": notices, "user": notices}
                step_errors: list[str] = []
            else:
                result, step_errors = expected(label, False, False)
            compare(
                f"{site}: step {label}",
                report["steps"][label],
                {
                    "booted": not_booted,
                    "diagnostics": [],
                    "displayed": [],
                    "encoding": encoding,
                    "handler": None,
                    "level": LEVEL[False],
                    "logged": [*step_errors, *probe_errors(label, False)],
                    "raised": RAISED,
                    "result": result,
                    "threw": None,
                },
            )
        compare(f"{site}: WPHX5207 lines of a front-end request", wphx_lines(stderr, "WPHX5207"), [])

        report, stderr = run_case(compose, service, admin, False, True, php_options, admin=True)
        compare(f"{site}: WPHX5207 lines of an admin request", wphx_lines(stderr, "WPHX5207"), messages)
        compare(f"{site}: private runtimes in an admin request", report["steps"]["load"]["booted"], not_booted)
        compare(f"{site}: active plugins after deactivating {first}", report.get("activePlugins"), files[1:])

        report, stderr = run_case(compose, service, {"bootClasses": boot_classes, "steps": [activate]}, False, True, php_options)
        step = report["steps"]["activate"]
        compare(f"{site}: activating {first}", step["result"], {"active": False, "died": messages[0], "error": None})
        compare(f"{site}: WPHX5207 lines of the front-end request that activates {first}", wphx_lines(stderr, "WPHX5207"), [])
        compare(f"{site}: WPHX5207 lines of the activation", step["diagnostics"], [f"WPHX5207 {messages[0]}"])
        compare(f"{site}: private runtimes after the activation", step["booted"], not_booted)

        restore = [utf8, activate] if site == "charset" else [activate]
        report, _ = run_case(compose, service, {"bootClasses": boot_classes, "steps": restore}, False, True)
        compare(f"{site}: activating {first} again on a site that meets both requirements", report["steps"]["activate"]["result"], {"active": True, "died": None, "error": None})
        compare(f"{site}: active plugins after the restore", report.get("activePlugins"), files)

    deleted = {"label": "charset", "entry": "delete-option", "name": "blog_charset"}
    report, _ = run_case(compose, service, {"bootClasses": boot_classes, "steps": [deleted]}, False, True)
    compare("missing blog_charset: get_option after delete_option", report["steps"]["charset"]["result"], False)
    try:
        check({(False, True): run_case(compose, service, plan, False, True)[0]}, plan, files, expected)
    except SystemExit as stopped:
        failures.append("missing blog_charset: the plugins did not start as on a UTF-8 site")
        first_difference = first_difference or f"missing blog_charset: {stopped}"
    report, _ = run_case(compose, service, {"bootClasses": boot_classes, "steps": [utf8]}, False, True)
    compare("missing blog_charset: restored blog_charset", report["steps"]["charset"]["result"], "UTF-8")

    if failures:
        raise SystemExit("a plugin whose private runtime cannot run did not stay out of the request:\n" + "\n".join(failures) + "\nFirst difference, " + first_difference)
    return {
        "encodings": {site: values[0] for site, values in sites.items()},
        "missingCharset": "started",
        "outcome": "passed",
        "sites": list(sites),
    }
