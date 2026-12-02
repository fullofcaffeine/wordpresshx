#!/usr/bin/env python3
"""Compile the Haxe project API against hook fixtures.

The positive fixture must produce the hand-written plan in
test/project-api/expected/hooks-plan.json. Each negative fixture must fail
with one positioned Haxe error: the expected line, the exact source text the
error range covers (or the line range of a multi-line entry), and the
expected message are written by hand below. The contract table that the wphx
plan reader uses must expand to the hand-written rows in CONTRACT_ROWS.

The generated adapter methods are checked at their own level: the CLI's
adapter generator, run on the Haxe interpreter, must print the hand-written
test/hook-adapter/expected/PrivateBridge.php.txt for a test-only action with
parameters and a filter, and that PHP must call the typed method on matching
arguments and report _doing_it_wrong only on mismatched ones.

Settings pages are checked the same way: the positive fixture must produce
test/project-api/expected/settings-plan.json, and the Settings API generator
must print test/settings-adapter/expected/SettingsAdapter.php.txt. That PHP,
run against recording stand-ins for the WordPress functions, must pass only
values of the setting's type to the typed sanitize method, keep the stored
value otherwise, route a stored text value through esc_attr, and print the
form only for a user with the capability.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
API = PACKAGE / "project-api"
FIXTURES = PACKAGE / "test/project-api"
ERROR = re.compile(
    r"^(?P<path>[^:]+\.hx):(?P<line>\d+): "
    r"(?:characters (?P<start>\d+)-(?P<end>\d+)|lines (?P<first>\d+)-(?P<last>\d+)) : (?P<message>.*)$"
)

# WordPress 7.0: do_action('init') passes nothing; apply_filters('the_title', $post_title, $post_id);
# do_action('admin_menu', '') in wp-admin/includes/menu.php; do_action('admin_init') in wp-admin/admin.php.
CONTRACT_ROWS = (
    "init action () Void\n"
    "the_title filter (String,Int) String\n"
    "admin_menu action (String) Void\n"
    "admin_init action () Void\n"
)

TITLE_CONTRACT = "`the_title` (title:String, postId:Int)"
ONE_CALL = "Each WordPress.plugin hooks entry must be exactly one Hook.action or Hook.filter call"
CONSTANT_PRIORITY = (
    "Hook priority must be a compile-time constant: an Int literal, Priority.Earliest, "
    "Priority.Default, Priority.Late, or Priority.of(<Int literal>)"
)

# case: (line, source text under the error range or "lines A-B", message)
NEGATIVE_CASES: dict[str, tuple[int, str, str]] = {
    "FilterWrongReturn": (
        6,
        "titleLength",
        "Hook.filter callback negative.FilterWrongReturn.titleLength returns Int, but `the_title` filters a String value",
    ),
    "FilterVoidReturn": (
        6,
        "logTitle",
        "Hook.filter callback negative.FilterVoidReturn.logTitle must return the filtered String value of `the_title`",
    ),
    "NullableFilterReturn": (
        6,
        "maybeTitle",
        "Hook.filter callback negative.NullableFilterReturn.maybeTitle return must not be nullable in this profile",
    ),
    "FilterWithoutValue": (
        6,
        "fixedTitle",
        "Hook.filter callback negative.FilterWithoutValue.fixedTitle must accept the filtered value `title:String` as its first parameter",
    ),
    "ActionReturnsValue": (
        6,
        "boot",
        "Hook.action callback negative.ActionReturnsValue.boot must return Void: "
        "WordPress ignores the return value of an action callback",
    ),
    "TooManyArguments": (
        6,
        "decorate",
        "Hook.filter callback negative.TooManyArguments.decorate accepts 3 arguments, "
        f"but WordPress passes at most 2 arguments to {TITLE_CONTRACT}",
    ),
    "ActionWithArguments": (
        6,
        "boot",
        "Hook.action callback negative.ActionWithArguments.boot accepts 1 argument, "
        "but WordPress passes at most 0 arguments to `init` ()",
    ),
    "WrongArgumentType": (
        6,
        "decorate",
        "Hook.filter callback negative.WrongArgumentType.decorate parameter postId has type String, "
        "but `the_title` passes postId:Int at position 2",
    ),
    "OptionalArgument": (
        6,
        "decorate",
        "Hook.filter callback negative.OptionalArgument.decorate parameter postId must be required; "
        "WordPress passes an exact prefix of the hook arguments",
    ),
    "DuplicateRegistration": (
        9,
        "Hook.filter(Hooks.theTitle, decorate, Priority.of(20))",
        "Duplicate hook registration: negative.DuplicateRegistration.decorate is already registered on "
        "`the_title` at priority 20; WordPress keeps one entry per callback and priority",
    ),
    "SharedAdapterName": (
        9,
        "NegativeTitles.decorate",
        "Hook callbacks negative.SharedAdapterName.decorate and negative.NegativeTitles.decorate would share "
        "one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
    ),
    "AnonymousCallback": (
        6,
        "(title:String) -> title",
        "Hook.filter callback must be a named public static method: WordPress removes a callback by its "
        "exact identity, which an anonymous function does not have",
    ),
    "PrivateCallback": (
        6,
        "decorate",
        "Hook.filter callback must be a public static method on a primary project class",
    ),
    "RuntimePriority": (8, "late", CONSTANT_PRIORITY),
    "KindMismatch": (6, "Hooks.theTitle", "`the_title` is a filter; register it with Hook.filter"),
    "StringHookName": (
        6,
        '"the_title"',
        "Hook.filter requires a reviewed hook reference from wordpresshx.WordPress.Hooks, such as Hooks.theTitle",
    ),
    "OutsidePlugin": (
        7,
        "Hook.action(Hooks.init, boot)",
        "Hook.action must be listed in WordPress.plugin({hooks: [...]})",
    ),
    "EntryNotRegistration": (8, "registrations", ONE_CALL),
    "LambdaEntry": (6, "() -> Hook.filter(Hooks.theTitle, decorate)", ONE_CALL),
    "TernaryEntry": (6, "false ? Hook.filter(Hooks.theTitle, decorate) : null", ONE_CALL),
    "BlockEntry": (8, "lines 8-11", ONE_CALL),
    "WrappedEntry": (6, "NegativeTitles.action(Hook.filter(Hooks.theTitle, decorate))", ONE_CALL),
    "SuperglobalParameter": (
        6,
        "decorate",
        "Hook.filter callback negative.SuperglobalParameter.decorate parameter _GET has the name of a PHP "
        "superglobal, which PHP does not allow as a parameter; rename it",
    ),
    "OutsideSourceRoot": (
        6,
        "StringTools.trim",
        "Hook.filter callback StringTools.trim must be declared in a project source root (src)",
    ),
    "SettingsMissingCapability": (
        8,
        "lines 8-13",
        "SettingsPage.options requires capability: the WordPress capability a user needs to open the page "
        "and save it, such as Capability.ManageOptions",
    ),
    "SettingsUnknownType": (
        13,
        "NegativeSettings.cleanCount",
        "Setting `hook_tracer_count` (from negative.NegativeSettings.cleanCount) has type Int, which is not a "
        "setting type in this profile; use String for a text field or Bool for a checkbox",
    ),
    "SettingsReturnType": (
        13,
        "NegativeSettings.isLong",
        "Setting.field sanitize callback negative.NegativeSettings.isLong accepts String but returns Bool; "
        "it must return the String value to store",
    ),
    "SettingsDuplicateSlug": (
        16,
        '"hook-tracer"',
        "Duplicate settings page slug `hook-tracer`: WordPress keeps one admin page and one settings group per slug",
    ),
    "SettingsDuplicateName": (
        21,
        '"hook_tracer_greeting"',
        "Duplicate setting `hook_tracer_greeting`: WordPress stores one option per name",
    ),
    "SettingsSlugPrefix": (
        9,
        '"general"',
        "SettingsPage.options slug `general` must be the plugin slug `hook-tracer` or start with `hook-tracer-`, "
        "in lowercase words joined by hyphens: WordPress asks plugins to prefix the names they own",
    ),
    "SettingsNamePrefix": (
        13,
        '"blogname"',
        "Setting.field name `blogname` must start with `hook_tracer_` (the plugin slug), use lowercase letters, "
        "digits, and underscores, and have at most 191 characters: WordPress asks plugins to prefix the options "
        "they own",
    ),
    "SettingsCapabilityString": (
        12,
        '"read"',
        "SettingsPage.options capability must be a Capability constant, such as Capability.ManageOptions, "
        "not a string: only reviewed capabilities are admitted",
    ),
    "SettingsMarkupLabel": (
        14,
        '"<b>Greeting</b>"',
        "Setting.field label is printed by WordPress as HTML; use 1 to 100 letters, digits, spaces, or "
        ". , : ; ! ? ( ) ' _ / -, with no leading or trailing space",
    ),
    "SettingsFieldOutsidePage": (
        7,
        'Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)',
        "Setting.field must be listed in SettingsPage.options({settings: [...]})",
    ),
    "SettingsAdapterCollision": (
        7,
        "Register_Settings",
        "Hook callback negative.SettingsAdapterCollision.Register_Settings has the name of the PHP adapter "
        "method register_settings that WordPressHx generates for a settings page; PHP method names are "
        "case-insensitive, so rename the callback",
    ),
    "SettingsEmpty": (13, "[]", "SettingsPage.options settings must list at least one Setting.field"),
    "SettingsCoreGroup": (
        9,
        '"media"',
        "SettingsPage.options slug `media` is a WordPress settings group; saving this page would also save every "
        "core option in that group, so use a longer slug such as `media-settings`",
    ),
    "SettingsMarkupMenuTitle": (
        11,
        '"Greeting & more"',
        "SettingsPage.options menuTitle is printed by WordPress as HTML; use 1 to 100 letters, digits, spaces, or "
        ". , : ; ! ? ( ) ' _ / -, with no leading or trailing space",
    ),
    "SettingsLongName": (
        14,
        '"hook_tracer_' + "x" * 180 + '"',
        "Setting.field name `hook_tracer_" + "x" * 180 + "` must start with `hook_tracer_` (the plugin slug), use "
        "lowercase letters, digits, and underscores, and have at most 191 characters: WordPress asks plugins to "
        "prefix the options they own",
    ),
    "SettingsNewlineName": (
        13,
        '"hook_tracer_greeting\\n"',
        "Setting.field name `hook_tracer_greeting\\n` must start with `hook_tracer_` (the plugin slug), use lowercase "
        "letters, digits, and underscores, and have at most 191 characters: WordPress asks plugins to prefix the "
        "options they own",
    ),
    "SettingsReservedSanitize": (
        13,
        "NegativeSettings.__trim",
        "Setting.field sanitize callback name __trim is reserved in the generated PHP adapter; rename the method",
    ),
    "SettingsNullable": (
        13,
        "NegativeSettings.maybeText",
        "Setting `hook_tracer_greeting` (from negative.NegativeSettings.maybeText) must not be nullable",
    ),
}

SUPPORT_CLASSES = {"NegativeTitles", "NegativeSettings"}

# Negative fixtures compiled under another project identity (the default is hook-tracer).
PROJECT_IDS = {"SettingsCoreGroup": "media"}


def compile_fixture(module: str, plan: Path, project_id: str = "hook-tracer") -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            "haxe",
            "-cp",
            str(API),
            "-cp",
            "src",
            module,
            "-D",
            f"wordpress-hx-project-id={project_id}",
            "-D",
            "wordpress-hx-profile=wp70-release",
            "-D",
            "wordpress-hx-source-roots=src",
            "-D",
            f"wordpress-hx-plan-output={plan}",
            "--no-output",
        ],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )


def check_positive(scratch: Path, module: str, expected_name: str) -> None:
    plan = scratch / expected_name
    result = compile_fixture(module, plan)
    if result.returncode != 0:
        raise SystemExit(f"positive fixture {module} failed to compile:\n{result.stderr}")
    expected = json.loads((FIXTURES / "expected" / expected_name).read_text(encoding="utf-8"))
    actual = json.loads(plan.read_text(encoding="utf-8"))
    if actual != expected:
        raise SystemExit(
            f"positive plan of {module} differs from the hand-written expectation:\n"
            + json.dumps(actual, indent=2, sort_keys=True)
        )


def check_contract_table() -> None:
    result = subprocess.run(
        ["haxe", "-cp", str(API), "-cp", "src", "-main", "contracts.PrintContracts", "--interp"],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0 or result.stdout != CONTRACT_ROWS:
        raise SystemExit(f"reviewed hook contract table differs:\n{result.stdout}{result.stderr}")


ADAPTER_RUNNER = r"""<?php
declare(strict_types=1);

namespace Private\Probe {
    final class Site
    {
        /** @var list<string> */
        public static $calls = array();

        public static function onSave(int $postId, bool $update): void
        {
            self::$calls[] = 'onSave(' . $postId . ',' . ($update ? 'true' : 'false') . ')';
        }

        public static function shout(string $title): string
        {
            self::$calls[] = 'shout(' . $title . ')';
            return strtoupper($title);
        }
    }
}

namespace {
    $wrong = array();

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        global $wrong;
        $wrong[] = $function;
    }

    require $argv[1];
    $results = array(
        'actionMatch' => \Acme\Probe\PrivateBridge::onSave(7, true),
        'actionMismatch' => \Acme\Probe\PrivateBridge::onSave('7'),
        'filterMatch' => \Acme\Probe\PrivateBridge::shout('seed'),
        'filterMismatch' => \Acme\Probe\PrivateBridge::shout(null),
    );
    echo json_encode(array('calls' => \Private\Probe\Site::$calls, 'results' => $results, 'wrong' => $wrong)), "\n";
}
"""

# Hand-written: matching calls reach the typed methods and report nothing; each
# mismatched call reports once and never reaches its typed method.
ADAPTER_BEHAVIOR = {
    "calls": ["onSave(7,true)", "shout(seed)"],
    "results": {"actionMatch": None, "actionMismatch": None, "filterMatch": "SEED", "filterMismatch": None},
    "wrong": ["Acme\\Probe\\PrivateBridge::onSave", "Acme\\Probe\\PrivateBridge::shout"],
}


def check_adapter_shapes(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(PACKAGE / "test/hook-adapter/src"),
            "-main",
            "hookadapter.PrintAdapters",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/hook-adapter/expected/PrivateBridge.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated hook adapters differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    bridge = scratch / "PrivateBridge.php"
    bridge.write_text(printed.stdout, encoding="utf-8")
    runner = scratch / "run-adapters.php"
    runner.write_text(ADAPTER_RUNNER, encoding="utf-8")
    executed = subprocess.run(["php", str(runner), str(bridge)], text=True, capture_output=True, check=False)
    if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != ADAPTER_BEHAVIOR:
        raise SystemExit(f"generated hook adapters behaved unexpectedly:\n{executed.stdout}{executed.stderr}")


SETTINGS_RUNNER = r"""<?php
declare(strict_types=1);

namespace Private\probe {
    final class Greeting
    {
        /** @var list<string> */
        public static $calls = array();

        public static function cleanText(string $value): string
        {
            self::$calls[] = 'cleanText(' . $value . ')';
            return trim($value);
        }

        public static function keepShout(bool $value): bool
        {
            self::$calls[] = 'keepShout(' . ($value ? 'true' : 'false') . ')';
            return $value;
        }
    }
}

namespace {
    $options = array();
    $errors = array();
    $can = false;

    function get_option(string $name, $default = false)
    {
        global $options;
        return array_key_exists($name, $options) ? $options[$name] : $default;
    }

    // Outside wp-admin, WordPress has not loaded add_settings_error.
    if ('with-errors' === $argv[2]) {
        function add_settings_error(string $setting, string $code, string $message): void
        {
            global $errors;
            $errors[] = $setting;
        }
    }

    function current_user_can(string $capability): bool
    {
        global $can;
        return $can && 'manage_options' === $capability;
    }

    function esc_attr(string $value): string
    {
        return '[esc_attr:' . $value . ']';
    }

    function esc_html(string $value): string
    {
        return '[esc_html:' . $value . ']';
    }

    function get_admin_page_title(): string
    {
        return 'Greeting settings';
    }

    function settings_fields(string $group): void
    {
        echo '[settings_fields:' . $group . ']';
    }

    function do_settings_sections(string $page): void
    {
        echo '[do_settings_sections:' . $page . ']';
    }

    function submit_button(): void
    {
        echo '[submit_button]';
    }

    function capture(callable $callback): string
    {
        ob_start();
        $callback();
        return (string) ob_get_clean();
    }

    require $argv[1];
    $bridge = '\\Acme\\Probe\\PrivateBridge';
    $results = array();
    $results['textValid'] = $bridge::sanitize_probe_plugin_greeting('  hello  ');
    $options['probe_plugin_greeting'] = 'kept';
    $results['textArray'] = $bridge::sanitize_probe_plugin_greeting(array('x'));
    $results['textNull'] = $bridge::sanitize_probe_plugin_greeting(null);
    $results['textInt'] = $bridge::sanitize_probe_plugin_greeting(7);
    $results['textBool'] = $bridge::sanitize_probe_plugin_greeting(true);
    $results['textObject'] = $bridge::sanitize_probe_plugin_greeting(new \stdClass());
    $options['probe_plugin_greeting'] = 7;
    $results['textArrayOverInvalidStored'] = $bridge::sanitize_probe_plugin_greeting(array('x'));
    $results['boxUnchecked'] = $bridge::sanitize_probe_plugin_shout(null);
    $results['boxChecked'] = $bridge::sanitize_probe_plugin_shout('1');
    $results['boxEmpty'] = $bridge::sanitize_probe_plugin_shout('');
    $results['boxZero'] = $bridge::sanitize_probe_plugin_shout('0');
    $results['boxFalse'] = $bridge::sanitize_probe_plugin_shout(false);
    $results['boxTrue'] = $bridge::sanitize_probe_plugin_shout(true);
    $options['probe_plugin_shout'] = '1';
    $results['boxOther'] = $bridge::sanitize_probe_plugin_shout('yes');
    $results['boxInt'] = $bridge::sanitize_probe_plugin_shout(1);
    $results['boxObject'] = $bridge::sanitize_probe_plugin_shout(new \stdClass());
    $options['probe_plugin_greeting'] = '"><script>alert(1)</script>';
    $results['textField'] = capture(array($bridge, 'field_probe_plugin_greeting'));
    $options['probe_plugin_greeting'] = false;
    $results['textFieldNotString'] = capture(array($bridge, 'field_probe_plugin_greeting'));
    $results['boxFieldStored'] = capture(array($bridge, 'field_probe_plugin_shout'));
    $options['probe_plugin_shout'] = '';
    $results['boxFieldEmpty'] = capture(array($bridge, 'field_probe_plugin_shout'));
    $results['pageWithoutCapability'] = capture(array($bridge, 'render_probe_plugin'));
    $can = true;
    $results['pageWithCapability'] = capture(array($bridge, 'render_probe_plugin'));
    echo json_encode(array('calls' => \Private\probe\Greeting::$calls, 'errors' => $errors, 'results' => $results)), "\n";
}
"""

# Hand-written: only values of the setting's type reach the typed methods; any
# other value keeps the stored value (or the type's empty value when the stored
# value has another type) and reports one settings error where WordPress has
# loaded add_settings_error. A checkbox reads null, false, "" and "0" as
# unchecked and true and "1" as checked.
SETTINGS_ERRORS = ["probe_plugin_greeting"] * 6 + ["probe_plugin_shout"] * 3
SETTINGS_BEHAVIOR = {
    "calls": [
        "cleanText(  hello  )",
        "keepShout(false)",
        "keepShout(true)",
        "keepShout(false)",
        "keepShout(false)",
        "keepShout(false)",
        "keepShout(true)",
    ],
    "results": {
        "textValid": "hello",
        "textArray": "kept",
        "textNull": "kept",
        "textInt": "kept",
        "textBool": "kept",
        "textObject": "kept",
        "textArrayOverInvalidStored": "",
        "boxUnchecked": False,
        "boxChecked": True,
        "boxEmpty": False,
        "boxZero": False,
        "boxFalse": False,
        "boxTrue": True,
        "boxOther": True,
        "boxInt": True,
        "boxObject": True,
        "textField": '<input type="text" id="probe_plugin_greeting" name="probe_plugin_greeting" '
        'value="[esc_attr:"><script>alert(1)</script>]" class="regular-text">',
        "textFieldNotString": '<input type="text" id="probe_plugin_greeting" name="probe_plugin_greeting" '
        'value="[esc_attr:]" class="regular-text">',
        "boxFieldStored": '<input type="checkbox" id="probe_plugin_shout" name="probe_plugin_shout" value="1" checked>',
        "boxFieldEmpty": '<input type="checkbox" id="probe_plugin_shout" name="probe_plugin_shout" value="1">',
        "pageWithoutCapability": "",
        "pageWithCapability": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>'
        '<form action="options.php" method="post">[settings_fields:probe-plugin]'
        "[do_settings_sections:probe-plugin][submit_button]</form></div>",
    },
}


def check_settings_adapter(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(API),
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(PACKAGE / "test/settings-adapter/src"),
            "-main",
            "settingsadapter.PrintSettings",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/settings-adapter/expected/SettingsAdapter.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated settings adapters differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    bridge_source, separator, _registrations = printed.stdout.partition("}\n<?php")
    if not separator:
        raise SystemExit("settings adapter output has no registration file")
    bridge = scratch / "SettingsBridge.php"
    bridge.write_text(bridge_source + "}\n", encoding="utf-8")
    runner = scratch / "run-settings.php"
    runner.write_text(SETTINGS_RUNNER, encoding="utf-8")
    for mode, errors in (("with-errors", SETTINGS_ERRORS), ("without-errors", [])):
        executed = subprocess.run(["php", str(runner), str(bridge), mode], text=True, capture_output=True, check=False)
        expected = {"calls": SETTINGS_BEHAVIOR["calls"], "errors": errors, "results": SETTINGS_BEHAVIOR["results"]}
        if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != expected:
            raise SystemExit(f"generated settings adapters behaved unexpectedly ({mode}):\n{executed.stdout}{executed.stderr}")


def check_negative(scratch: Path, case: str, line: int, token: str, message: str) -> None:
    plan = scratch / f"{case}.json"
    result = compile_fixture(f"negative.{case}", plan, PROJECT_IDS.get(case, "hook-tracer"))
    if result.returncode == 0:
        raise SystemExit(f"{case}: compiled, but a positioned error was expected")
    first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
    match = ERROR.match(first)
    if match is None:
        raise SystemExit(f"{case}: error has no Haxe source position:\n{result.stderr}")
    if match["path"] != f"src/negative/{case}.hx" or int(match["line"]) != line:
        raise SystemExit(f"{case}: error points at {match['path']}:{match['line']}, expected line {line}:\n{first}")
    if match["first"] is not None:
        covered = f"lines {match['first']}-{match['last']}"
    else:
        source_line = (FIXTURES / match["path"]).read_text(encoding="utf-8").splitlines()[line - 1]
        covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    if covered != token:
        raise SystemExit(f"{case}: error range covers {covered!r}, expected {token!r}:\n{first}")
    if match["message"] != message:
        raise SystemExit(f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {message}")


def main() -> None:
    version = subprocess.run(["haxe", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    if version != "4.3.7":
        raise SystemExit(f"project API hook test requires Haxe 4.3.7, found {version}")
    fixtures = sorted(path.stem for path in (FIXTURES / "src/negative").glob("*.hx") if path.stem not in SUPPORT_CLASSES)
    if fixtures != sorted(NEGATIVE_CASES):
        raise SystemExit(f"negative fixture files and expectations differ: {fixtures} vs {sorted(NEGATIVE_CASES)}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-project-api-") as raw:
        scratch = Path(raw)
        check_contract_table()
        check_adapter_shapes(scratch)
        check_settings_adapter(scratch)
        check_positive(scratch, "fixture.hooks.Site", "hooks-plan.json")
        check_positive(scratch, "fixture.settings.Site", "settings-plan.json")
        for case, (line, token, message) in NEGATIVE_CASES.items():
            check_negative(scratch, case, line, token, message)
    print(
        "WordPressHx project API hooks and settings passed: contract table, adapter shapes, 2 positive plans, "
        f"{len(NEGATIVE_CASES)} positioned compile errors"
    )


if __name__ == "__main__":
    main()
    sys.exit(0)
