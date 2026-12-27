#!/usr/bin/env python3
"""Build scaffolded plugins whose markup package is server HXX, through `wphx build`.

A plugin's `<package>.markup` package is compiled through reflaxe.php with
server HXX into the plugin's public PHP, in the namespace `<plugin
namespace>\\Markup`. Its hook callbacks return ServerMarkup, which the
generated adapter returns to WordPress. The test checks:

- two fresh projects build byte-identical plugin trees and ZIPs, and a replay
  is an ownership no-op;
- a third project whose markup module takes its imports from the package's
  import.hx, which `wphx new plugin` writes, builds the same plugin folder and
  ZIP, byte for byte (import.hx is not a module of the markup package);
- dist/typed-news.zip holds exactly the published plugin folder, markup
  classes included, below one typed-news/ folder;
- the markup classes, the loader, and the adapter equal the goldens reviewed
  by hand in packages/cli/test/plugin-markup/expected;
- markup code that reflaxe.php does not compile, stock code that calls the
  markup package, a callback whose return type differs between the stock and
  the reflaxe.php compile (`#if`), and a project module in an SDK package fail
  during Haxe typing at the authored position and change no output;
- a plugin with both stock callbacks (private runtime) and a markup callback
  loads the markup classes before its adapter, ships no markup class in its
  stock runtime (not even a `@:keep @:native` one), and the CLI refuses a plan
  that a project macro rewrote to break the markup-lane rules or to wire the
  adapter to a String helper of the markup package;
- ordinary helper code that markup calls passes the PHP quality gate of the
  build: calls of a class's own methods, comparisons, Int arithmetic, arrays,
  ++ and +=, for loops over a range, switches, default arguments, methods
  with parameters of mixed types, calls as statements, methods that return
  lists and records, and names and logic about which PHP's linters have opinions;
- WordPress 7.0 runs two such plugins, typed-news and typed-shop, side by
  side, each with its own copy of the same shared helper class, and renders
  their markup with hostile input escaped (test-plugin-markup-wordpress.sh).
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from importlib import import_module  # noqa: E402

plugin_production = import_module("test-plugin-production")
plugin_blocks = import_module("test-plugin-blocks")
Runtime = plugin_production.Runtime
exact_environment = plugin_production.exact_environment
run_checks = plugin_production.run_checks
output_snapshot = plugin_production.output_snapshot
assert_public_plugin_permissions = plugin_production.assert_public_plugin_permissions

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-markup"
BADGE_PATH = "includes/markup/modules/5_typed/4_news/6_markup/10_TitleBadge/10_TitleBadge.php"
HTML_PATH = "includes/markup/modules/6_shared/4_Html/4_Html.php"
RUNTIME_PATH = "includes/markup/runtime/ReflaxePhpStringRuntime.php"
INT_RUNTIME_PATH = "includes/markup/runtime/ReflaxePhpInt32Runtime.php"

SITE_SOURCE = """package {package};

import {package}.markup.TitleBadge;
import wordpresshx.WordPress;

/** Haxe-owned plugin authority; identity and native PHP are derived. */
final class Site {{
\tpublic static final definition = WordPress.plugin({{hooks: [Hook.filter(Hooks.theTitle, TitleBadge.decorate)]}});
}}
"""

# toUpperCase becomes mb_convert_case, which only the mbstring extension has.
LOUD_SOURCE = """package typed.shop.markup;

final class Loud {
\tpublic static function heading(text:String):ServerMarkup {
\t\treturn <h2>{text.toUpperCase()}</h2>;
\t}
}
"""

# Stock callbacks (private runtime) next to the markup callback.
MIXED_SITE_SOURCE = """package typed.news;

import typed.news.markup.TitleBadge;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\thooks: [
\t\t\tHook.filter(Hooks.theTitle, bracketTitle, Priority.of(5)),
\t\t\tHook.filter(Hooks.theTitle, TitleBadge.decorate)
\t\t]
\t});

\tpublic static function bracketTitle(title:String):String {
\t\treturn "[" + title + "]";
\t}
}
"""

# reflaxe.php does not compile every method of String.
UNSUPPORTED_SOURCE = """package typed.news.markup;

final class Shout {
\tpublic static function shout(title:String):String {
\t\treturn title + title.lastIndexOf("!");
\t}
}
"""
UNSUPPORTED_LINE = 5

# wordpresshx.api runs only in stock Haxe code; the reflaxe.php compile of the
# markup package refuses it (WordPress.rejectApiInMarkup), before reflaxe.php
# reports the Null<Post> local it cannot lower.
API_USE_SOURCE = """package typed.news.markup;

import wordpresshx.api.Post;
import wordpresshx.api.Posts;

final class Latest {
\tpublic static function title(postId:Int):String {
\t\tfinal post = Posts.find(Post, postId);
\t\treturn post == null ? "" : post.title;
\t}
}
"""
API_USE_LINE = 8

# A PostDate has its functions only in stock Haxe code: a loader formats the date for the markup.
DATE_USE_SOURCE = """package typed.news.markup;

import wordpresshx.api.Post;

final class Day {
\tpublic static function day(post:Post):String {
\t\treturn post.date.formatDate();
\t}
}
"""
DATE_USE_LINE = 7

# Stock Haxe code may not call the markup package (WordPress.markupLane).
CROSS_LANE_SITE_SOURCE = SITE_SOURCE.format(package="typed.news").replace(
    "}\n",
    "\n\tpublic static function plainBadge(title:String):String {\n"
    "\t\treturn Std.string(TitleBadge.decorate(title, 0));\n"
    "\t}\n}\n",
)
CROSS_LANE_LINE = 11

# A callback whose stock signature returns ServerMarkup but whose reflaxe.php
# compile returns String would hand WordPress its raw input; the reflaxe.php
# compile checks every planned callback (WordPress.checkMarkupCallbacks).
IFDEF_FROM = (
    "\tpublic static function decorate(title:String, postId:Int):ServerMarkup {\n"
    "\t\treturn <span class=\"typed-title\" data-title={title} data-length={Html.characters(title)}>{title} <small>#{postId} {Html.next(postId)}</small></span>;\n\t}"
)
IFDEF_TO = (
    "\tpublic static function decorate(title:String, postId:Int):#if reflaxe_php_library String #else ServerMarkup #end {\n"
    '\t\treturn title + "#" + Std.string(postId);\n\t}'
)
IFDEF_LINE = 14
SIGNATURE_MISMATCH = "but the markup package declares `typed.news.markup.TitleBadge.{method}` as"

# Ordinary helper code, compiled into the plugin through NOTES_SOURCE. The PHP quality gate of the build refused its PHP.
HELPERS_FIXTURE = ROOT / "compiler/reflaxe.php/test/differential/helper-code/src/differential/Main.hx"
# `++`, `+=`, an if without else, `for` over a range, switch, default arguments, methods with parameters of mixed types,
# calls whose result is not used and the like, in several classes.
EVERYDAY_FIXTURE = ROOT / "compiler/reflaxe.php/test/differential/everyday-code/src/differential/Main.hx"
EVERYDAY_CLASSES = ("Counting", "Choosing", "Comparing", "Text", "Looping", "Listing", "Repeating", "States", "Switching", "Defaults", "Signatures", "Calling", "Ticket", "Seat")
# Methods that return lists and records, and locals that hold them.
LISTS_FIXTURE = ROOT / "compiler/reflaxe.php/test/differential/lists-and-records/src/differential/Main.hx"
LISTS_CLASSES = ("Steps", "Lists", "Records", "Menu", "Sharing")
# The functions of Haxe's standard library for lists, text and numbers, one class in each file.
STANDARD_FIXTURE = ROOT / "compiler/reflaxe.php/test/differential/standard-library/src/differential"
STANDARD_CLASSES = ("Steps", "Helpers", "Lists", "Reading", "Sorting", "Texts", "Numbers")
# Valid Haxe about which PHP's linters have findings that are the author's choice (reflaxe-php-author-choices in
# tooling/php-quality/toolchain.json): an unused parameter, parameters named `list` and `string`, a method name with an
# underscore, an empty branch, a count in a loop's condition, conditions that are always true, code after a return, and "Wordpress".
NOTES_SOURCE = """package typed.news.markup;

import typed.news.Everyday;
import typed.news.Helpers;
import typed.news.lists.Steps;

final class Notes {
\tpublic static function note(count:Int, unused:String):String {
\t\treturn Helpers.sizes(count) + _joined(["Wordpress", Helpers.sum(count, 1)], "; ") + Std.string(steps(count)) + Counting.postfix(count) + shown();
\t}

\tstatic function shown():String {
\t\ttyped.news.standard.Helpers.show();
\t\ttyped.news.standard.Lists.show();
\t\ttyped.news.standard.Reading.show();
\t\ttyped.news.standard.Sorting.show();
\t\ttyped.news.standard.Texts.show();
\t\ttyped.news.standard.Numbers.show();
\t\treturn "";
\t}

\tstatic function _joined(list:Array<String>, string:String):String {
\t\tif (true) {
\t\t\treturn list.join(string);
\t\t} else {
\t\t\treturn "";
\t\t}
\t}

\tstatic function steps(count:Int):Int {
\t\tfinal sizes = [count, 1];
\t\tvar step = 0;
\t\twhile (step < sizes.length) {
\t\t\tstep = step + 1;
\t\t}
\t\tif (1 < 2) {
\t\t\tstep = step + 1;
\t\t} else {}
\t\treturn step;
\t\treturn count;
\t}
}
"""

# A String helper in the markup package that a rewritten plan could point the adapter at.
RAW_HELPER = '\tpublic static function raw(title:String, postId:Int):String {\n\t\treturn title + "#" + Std.string(postId);\n\t}\n\n'
RAW_LINE = 13

# A project module in a package the SDK owns: in the markup compile it could replace the escaping lowerer.
SHADOW_PATH = "src/wordpress/hx/hxx/_internal/ServerHxxLowerer.hx"
SHADOW_SOURCE = "package wordpress.hx.hxx._internal;\n\nclass ServerHxxLowerer {}\n"

# A markup class that @:keep and @:native would otherwise carry into the stock runtime.
HIDDEN_SOURCE = """package typed.news.markup;

import wordpress.hx.hxx.ServerMarkup;

@:keep @:native("hidden.Thing")
final class Hidden {
\tpublic static function render(text:String):ServerMarkup {
\t\treturn <strong>{text}</strong>;
\t}
}
"""

# A project macro can rewrite the plan JSON; the plan reader rechecks the lane rules.
MARKUP_PLAN_TAMPERING = (
    (
        '"methodName":"decorate","parameters":[{"name":"title","type":"String"},{"name":"postId","type":"Int"}],"returnType":"ServerMarkup"',
        '"methodName":"decorate","parameters":[{"name":"title","type":"String"},{"name":"postId","type":"Int"}],"returnType":"String"',
        "plugin hook callback typed.news.markup.TitleBadge.decorate must return ServerMarkup exactly when it is in the markup package",
    ),
    (
        '"methodName":"bracketTitle","parameters":[{"name":"title","type":"String"}],"returnType":"String"',
        '"methodName":"bracketTitle","parameters":[{"name":"title","type":"String"}],"returnType":"ServerMarkup"',
        "plugin hook callback typed.news.Site.bracketTitle must return ServerMarkup exactly when it is in the markup package",
    ),
    (
        '"parameters":[{"name":"title","type":"String"},{"name":"postId","type":"Int"}]',
        '"parameters":[{"name":"title","type":"ServerMarkup"},{"name":"postId","type":"Int"}]',
        "plugin hook callback parameter cannot be Void or ServerMarkup",
    ),
    # The markup package gets plain values only: a HookPost can read WordPress.
    (
        '"methodName":"decorate","parameters":[{"name":"title","type":"String"},{"name":"postId","type":"Int"}]',
        '"methodName":"decorate","parameters":[{"name":"title","type":"String"},{"name":"postId","type":"WP_Post"}]',
        "plugin hook callback typed.news.markup.TitleBadge.decorate of the markup package cannot take a WP_Post",
    ),
)
ABSOLUTE_PATH = re.compile(r"(?:^|[\s(\"'])/[A-Za-z0-9_.-]+/")


def install_markup(project: Path, package: str) -> None:
    """The fixture's markup package and shared helper, and a Site that registers the markup callback."""
    source = project / "src"
    markup = source / package.replace(".", "/") / "markup"
    # wphx new plugin already wrote markup/import.hx.
    markup.mkdir(parents=True, exist_ok=True)
    text = (FIXTURE / "src/markup/TitleBadge.hx").read_text()
    (markup / "TitleBadge.hx").write_text(text.replace("package typed.news.markup;", f"package {package}.markup;"))
    (source / "shared").mkdir()
    (source / "shared/Html.hx").write_text((FIXTURE / "src/shared/Html.hx").read_text())
    (source / package.replace(".", "/") / "Site.hx").write_text(SITE_SOURCE.format(package=package))


def scaffold(runtime: Runtime, evidence: Path, name: str, slug: str, package: str) -> Path:
    parent = evidence / name
    parent.mkdir()
    runtime.scaffold(["new", "plugin", slug, "--project", str(parent)])
    project = parent / slug
    install_markup(project, package)
    return project


def diagnostic(documents: list[dict[str, object]]) -> dict[str, object]:
    return next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]


def expect_typing_failure(
    runtime: Runtime, project: Path, relative: str, source: str, located: str, contains: str, code: str = "WPHX2002", fix: str = ""
) -> str:
    """A failure at the authored position (in the message, or as the diagnostic path), with no output change."""
    path = project / relative
    original = path.read_text() if path.exists() else None
    folders = [folder for folder in path.parents if not folder.exists()]
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(source)
    try:
        before = output_snapshot(project)
        failure = diagnostic(runtime.command(project, "build", expected=5))
        assert failure["code"] == code, failure
        # A Haxe error, with or without a check's own WPHX7nnn code, names its position in the message.
        if code != "WPHX2002" and not code.startswith("WPHX7"):
            assert failure["source"]["path"] == located, failure
            located = ""
        message = str(failure["message"])
        assert located in message and contains in message, message
        assert fix in json.dumps(failure), failure
        assert str(project) not in message and ABSOLUTE_PATH.search(message) is None, message
        assert output_snapshot(project) == before, f"a failed build changed the output: {located}"
        return message
    finally:
        if original is None:
            path.unlink()
        else:
            path.write_text(original)
        for folder in folders:
            folder.rmdir()


def check_prelude(runtime: Runtime, evidence: Path, expected: Path) -> None:
    """TitleBadge with its imports in markup/import.hx builds the plugin of `expected`, byte for byte.

    Haxe adds the imports of a package's import.hx to every module of the
    package. The scaffold writes markup/import.hx; the reflaxe.php compile
    must not take it for a module of the markup package.
    """
    project = scaffold(runtime, evidence, "prelude", "typed-news", "typed.news")
    markup = project / "src/typed/news/markup"
    badge = markup / "TitleBadge.hx"
    source = badge.read_text()
    imports = [line for line in source.splitlines() if line.startswith("import ")]
    assert imports == [
        "import shared.Html;",
        "import wordpress.hx.hxx.ServerMarkup;",
        "import wordpress.hx.output.ValidatedUrl;",
    ], imports
    badge.write_text("".join(line + "\n" for line in source.splitlines() if not line.startswith("import ")))
    prelude = markup / "import.hx"
    # ServerMarkup comes from the scaffold's `import wordpress.hx.hxx.*;`.
    assert "import wordpress.hx.hxx.*;\n" in prelude.read_text()
    prelude.write_text(prelude.read_text() + "import shared.Html;\nimport wordpress.hx.output.ValidatedUrl;\n")
    documents = runtime.command(project, "build")
    assert any(value.get("event") == "build-published" for value in documents)
    # The plugin and its ZIP; dist/wordpress-hx-build.json differs, because its fingerprint is that of the inputs.
    plugin = "build/wordpress/typed-news"
    assert plugin_production.snapshot(project / plugin) == plugin_production.snapshot(expected / plugin), "the plugin differs with the prelude"
    archive = "dist/typed-news.zip"
    assert (project / archive).read_bytes() == (expected / archive).read_bytes(), "the plugin ZIP differs with the prelude"


def build_shop(runtime: Runtime, evidence: Path) -> Path:
    """A second plugin, with a helper that needs the mbstring extension."""
    shop = scaffold(runtime, evidence, "shop", "typed-shop", "typed.shop")
    (shop / "src/typed/shop/markup/Loud.hx").write_text(LOUD_SOURCE)
    runtime.command(shop, "build")
    return shop


def check_goldens(plugin: Path) -> None:
    for name, relative in (
        ("TitleBadge.php", BADGE_PATH),
        ("Html.php", HTML_PATH),
        ("autoload.php", "includes/autoload.php"),
        ("PrivateBridge.php", "includes/PrivateBridge.php"),
    ):
        expected = (FIXTURE / "expected" / name).read_text()
        actual = (plugin / relative).read_text()
        assert actual == expected, f"{relative} differs from the reviewed golden {name}:\n{actual}"
    registrations = (plugin / "includes/register-adapters.php").read_text()
    assert registrations == (
        "<?php\n\ndeclare(strict_types=1);\n\n"
        "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n"
        "\\add_filter( 'the_title', array( \\Typed\\News\\PrivateBridge::class, 'decorate' ), 10, 2 );\n"
    ), registrations


def helper_source() -> str:
    """The class of ordinary helpers whose PHP the compiler's differential fixture compares with Haxe, in the plugin."""
    source = HELPERS_FIXTURE.read_text()
    return "package typed.news;\n\n" + source[source.index("final class Helpers {") :]


def everyday_source() -> str:
    """The classes of the everyday-code fixture."""
    return "package typed.news;\n\n" + fixture_classes(EVERYDAY_FIXTURE.read_text())


def lists_source() -> str:
    """The types and classes of the fixture whose methods return lists and records, in a package of their own."""
    source = LISTS_FIXTURE.read_text()
    types = source[source.index("typedef Digest") : source.index("/**\n\tMethods that return")]
    return "package typed.news.lists;\n\n" + types + fixture_classes(source)


def standard_source(name: str) -> str:
    """One class of the standard-library fixture, in a package of its own, without the one line that prints."""
    source = (STANDARD_FIXTURE / f"{name}.hx").read_text().replace("package differential;", "package typed.news.standard;", 1)
    printing = "\t\tSys.println(line);\n"
    assert source.count(printing) == (1 if name == "Steps" else 0) and source.count("Sys.") == source.count(printing)
    return source.replace(printing, "")


def fixture_classes(source: str) -> str:
    """The classes after a fixture's Main, without the one line that prints, which a plugin's markup may not do."""
    printing = '\t\tSys.println("  step " + value);\n'
    assert source.count(printing) == 1
    return source[source.index("final class Steps {") :].replace(printing, "")


def check_mbstring(plugin: Path, quiet: Path) -> None:
    """Only a plugin whose markup calls mb_convert_case starts through a file that checks for it."""
    start = (plugin / "includes/runtime.php").read_text()
    assert start.startswith(
        "<?php\n\ndeclare(strict_types=1);\n\n"
        "if ( ! defined( 'ABSPATH' ) ) {\n\treturn false;\n}\n"
        "return ( static function (): bool {\n"
        "\tif ( ! function_exists( 'mb_convert_case' ) || ! defined( 'MB_CASE_UPPER_SIMPLE' ) ) {\n"
        "\t\t$runtime_requirement = 'Typed Shop (typed-shop) cannot run: it needs the PHP mbstring extension.';\n"
    ) and start.endswith("\t\treturn false;\n\t}\n\treturn true;\n} )();\n"), start
    assert "if ( true !== ( require __DIR__ . '/runtime.php' ) ) {" in (plugin / "includes/autoload.php").read_text()
    for path in quiet.rglob("*.php"):
        assert "mb_convert_case" not in path.read_text(), path


def check_mixed(runtime: Runtime, project: Path) -> list[str]:
    """Stock callbacks keep the private runtime; the loader starts it, lists the markup classes, then loads the adapter."""
    site = project / "src/typed/news/Site.hx"
    original = site.read_text()
    site.write_text(MIXED_SITE_SOURCE)
    runtime.command(project, "build")
    plugin = project / "build/wordpress/typed-news"
    loader = (plugin / "includes/autoload.php").read_text()
    assert loader == (
        "<?php\n\ndeclare(strict_types=1);\n\n"
        "if ( ! defined( 'ABSPATH' ) ) {\n\treturn false;\n}\n"
        "if ( true !== ( require __DIR__ . '/runtime.php' ) ) {\n\treturn false;\n}\n"
        "spl_autoload_register( static function (string $class_name): void {\n"
        "\t$class_files = array(\n"
        "\t\t'Typed\\\\News\\\\Markup\\\\ReflaxePhpInt32Runtime'  => __DIR__ . '/markup/runtime/ReflaxePhpInt32Runtime.php',\n"
        "\t\t'Typed\\\\News\\\\Markup\\\\ReflaxePhpStringRuntime' => __DIR__ . '/markup/runtime/ReflaxePhpStringRuntime.php',\n"
        "\t\t'Typed\\\\News\\\\Markup\\\\Hx_6_shared_4_Html'      => __DIR__ . '/markup/modules/6_shared/4_Html/4_Html.php',\n"
        "\t\t'Typed\\\\News\\\\Markup\\\\Hx_5_typed_4_news_6_markup_10_TitleBadge' => __DIR__ . '/markup/modules/5_typed/4_news/6_markup/10_TitleBadge/10_TitleBadge.php',\n"
        "\t);\n"
        "\tif ( isset( $class_files[ $class_name ] ) ) {\n\t\trequire_once $class_files[ $class_name ];\n\t}\n"
        "} );\n"
        "require_once __DIR__ . '/Bootstrap.php';\n"
        "require_once __DIR__ . '/PrivateBridge.php';\n"
        "require_once __DIR__ . '/register-adapters.php';\n"
        "return true;\n"
    ), loader
    bridge = (plugin / "includes/PrivateBridge.php").read_text()
    assert "return \\Typed\\News\\Markup\\Hx_5_typed_4_news_6_markup_10_TitleBadge::decorate( $title, (int) $postId );" in bridge, bridge
    prefix = plugin_production.expected_private_prefix("typed-news")[0].replace(".", "\\")
    assert f"return (string) \\{prefix}\\typed\\news\\Site::bracketTitle( $title );" in bridge, bridge
    emission = json.loads((project / "build/wordpress/.wphx/plugin-emission.json").read_text())
    assert emission["privateRuntime"]["privateClasses"] == [f"{prefix}\\typed\\news\\Site"], emission["privateRuntime"]
    assert emission["markup"]["classFileCount"] == 4, emission["markup"]
    assert not any("/markup/" in entry["path"] for entry in emission["files"] if entry["lane"] == "private-stock-haxe-runtime"), emission
    reject_tampered_plans(runtime, project)
    reject_rewired_callback(runtime, project)
    hidden = project / "src/typed/news/markup/Hidden.hx"
    hidden.write_text(HIDDEN_SOURCE)
    helpers = project / "src/typed/news/Helpers.hx"
    helpers.write_text(helper_source())
    everyday = project / "src/typed/news/Everyday.hx"
    everyday.write_text(everyday_source())
    lists = project / "src/typed/news/lists/Steps.hx"
    lists.parent.mkdir()
    lists.write_text(lists_source())
    standard = project / "src/typed/news/standard"
    standard.mkdir()
    for name in STANDARD_CLASSES:
        (standard / f"{name}.hx").write_text(standard_source(name))
    notes = project / "src/typed/news/markup/Notes.hx"
    notes.write_text(NOTES_SOURCE)
    # Importing a module types it in the stock compile; @:keep would then keep the class.
    site.write_text(MIXED_SITE_SOURCE.replace("import typed.news.markup.TitleBadge;", "import typed.news.markup.Hidden;\nimport typed.news.markup.TitleBadge;"))
    runtime.command(project, "build")
    shipped = [path for path in (plugin / "private").rglob("*") if "hidden" in path.as_posix().lower() or "thing" in path.as_posix().lower()]
    assert shipped == [], shipped
    # The markup lane still compiles it, under its @:native class name.
    markup_classes = [path.read_text() for path in (plugin / "includes/markup").rglob("*.php")]
    assert sum("\nclass Hx_6_hidden_5_Thing {\n" in source for source in markup_classes) == 1, markup_classes
    # The build accepted the PHP of every helper, and compiled each class.
    everyday_names = [f"Hx_5_typed_4_news_{len(name)}_{name}" for name in EVERYDAY_CLASSES]
    lists_names = [f"Hx_5_typed_4_news_5_lists_{len(name)}_{name}" for name in LISTS_CLASSES]
    standard_names = [f"Hx_5_typed_4_news_8_standard_{len(name)}_{name}" for name in STANDARD_CLASSES]
    for name in ("Hx_5_typed_4_news_7_Helpers", "Hx_5_typed_4_news_6_markup_5_Notes", *everyday_names, *lists_names, *standard_names):
        assert sum(f"\nclass {name} {{\n" in source for source in markup_classes) == 1, markup_classes
    hidden.unlink()
    helpers.unlink()
    everyday.unlink()
    lists.unlink()
    lists.parent.rmdir()
    for name in STANDARD_CLASSES:
        (standard / f"{name}.hx").unlink()
    standard.rmdir()
    notes.unlink()
    site.write_text(original)
    runtime.command(project, "build")
    return emission["privateRuntime"]["privateClasses"]


def reject_tampered_plans(runtime: Runtime, project: Path) -> None:
    """The CLI refuses a rewritten plan before it emits any PHP."""
    good = (project / "src/typed/news/Site.hx").read_text()
    before = output_snapshot(project)

    def reject(copy: Path, case: tuple[str, str, str]) -> None:
        original, replacement, message = case
        tampered = good.replace(
            "final class Site {",
            f"@:build(typed.news.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{",
        )
        assert tampered != good
        (copy / "src/typed/news/Tamper.hx").write_text(plugin_production.TAMPER_MACRO)
        (copy / "src/typed/news/Site.hx").write_text(tampered)
        failure = diagnostic(runtime.command(copy, "build", expected=5))
        assert failure["code"] == "WPHX3301" and failure["message"] == message, failure
        assert output_snapshot(copy) == before

    runtime.no_write += len(plugin_production.on_project_copies(project, MARKUP_PLAN_TAMPERING, reject))


def reject_rewired_callback(runtime: Runtime, project: Path) -> None:
    """A plan rewritten to wire the adapter to a String helper fails in the reflaxe.php compile."""
    site = project / "src/typed/news/Site.hx"
    badge = project / "src/typed/news/markup/TitleBadge.hx"
    tamper = project / "src/typed/news/Tamper.hx"
    good_site = site.read_text()
    good_badge = badge.read_text()
    before = output_snapshot(project)
    badge.write_text(good_badge.replace("final class TitleBadge {\n", "final class TitleBadge {\n" + RAW_HELPER, 1))
    tamper.write_text(plugin_production.TAMPER_MACRO)
    site.write_text(good_site.replace(
        "final class Site {",
        "@:build(typed.news.Tamper.install('\"methodName\":\"decorate\"', '\"methodName\":\"raw\"'))\nfinal class Site {",
    ))
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
        message = str(failure["message"])
        assert failure["code"] == "WPHX7005", failure
        assert f"src/typed/news/markup/TitleBadge.hx:{RAW_LINE}:" in message and SIGNATURE_MISMATCH.format(method="raw") in message, message
        assert output_snapshot(project) == before
        runtime.no_write += 1
    finally:
        tamper.unlink()
        site.write_text(good_site)
        badge.write_text(good_badge)


def run(shared_runtime: Path) -> dict[str, object]:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-plugin-markup-") as raw:
        evidence = Path(raw)
        runtime_root = plugin_blocks.private_runtime(shared_runtime, evidence)
        runtime = Runtime(runtime_root, exact_environment())
        first = scaffold(runtime, evidence, "first", "typed-news", "typed.news")
        second = scaffold(runtime, evidence, "second", "typed-news", "typed.news")
        for documents in run_checks([lambda project=project: runtime.command(project, "build") for project in (first, second)]):
            assert any(value.get("event") == "build-published" for value in documents)
        assert output_snapshot(first) == output_snapshot(second), "two fresh builds differ"
        shop, _ = run_checks([lambda: build_shop(runtime, evidence), lambda: check_prelude(runtime, evidence, first)])

        plugin = first / "build/wordpress/typed-news"
        plugin_files = [
            "typed-news.php",
            "includes/Bootstrap.php",
            "includes/PrivateBridge.php",
            "includes/autoload.php",
            "includes/register-adapters.php",
            BADGE_PATH,
            HTML_PATH,
            RUNTIME_PATH,
            INT_RUNTIME_PATH,
            "third-party-licenses.txt",
        ]
        assert sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()) == sorted(plugin_files)
        assert_public_plugin_permissions(plugin)
        # The plugin ZIP holds the markup classes with the rest of the plugin.
        plugin_blocks.assert_package_holds(first, "typed-news", plugin_files)
        # A direct request must leave PHP's loader list alone, even with no WordPress functions available.
        direct = subprocess.run(
            ["php", "-r", "$before = spl_autoload_functions(); require $argv[1]; echo (int) ($before === spl_autoload_functions());",
             str(plugin / "includes/autoload.php")],
            capture_output=True, check=True,
        )
        assert (direct.stdout, direct.stderr) == (b"1", b""), direct
        check_goldens(plugin)
        emission = json.loads((first / "build/wordpress/.wphx/plugin-emission.json").read_text())
        assert emission["schema"] == "wordpress-hx.plugin-emission.v4", emission["schema"]
        assert emission["privateRuntime"] is None and emission["runtimeHxxDependency"] is False
        assert emission["markup"] == {
            "classFileCount": 4,
            "compiler": "reflaxe.php",
            "namespace": "Typed\\News\\Markup",
            "package": "typed.news.markup",
        }, emission["markup"]
        lanes = {entry["path"]: entry["lane"] for entry in emission["files"]}
        assert all(lanes[path] == "public-markup" for path in (BADGE_PATH, HTML_PATH, RUNTIME_PATH, INT_RUNTIME_PATH)), lanes
        plan = json.loads((first / "build/wordpress/.wphx/plugin-plan.json").read_text())
        assert [hook["callback"]["className"] for hook in plan["hooks"]] == ["typed.news.markup.TitleBadge"], plan["hooks"]
        quality = json.loads((first / "build/wordpress/.wphx/php-quality.json").read_text())
        assert quality["checks"]["publicPhpFileCount"] == 9 and quality["checks"]["privatePhpFileCount"] == 0, quality["checks"]

        before_replay = output_snapshot(first)
        replay = runtime.command(first, "build")
        ownership = next(
            value for value in replay if value.get("event") == "stage-completed" and value.get("stage") == "ownership-publish"
        )
        assert ownership["payload"]["reason"] == "no-op"
        assert output_snapshot(first) == before_replay

        badge_source = (first / "src/typed/news/markup/TitleBadge.hx").read_text()
        # Each on a copy of the built project; check_mixed below refuses a plan in the project itself, then builds it.
        refused = plugin_production.on_project_copies(
            first,
            [
                (
                    "src/typed/news/markup/Shout.hx",
                    UNSUPPORTED_SOURCE,
                    f"src/typed/news/markup/Shout.hx:{UNSUPPORTED_LINE}:",
                    "reflaxe.php",
                ),
                (
                    "src/typed/news/markup/Latest.hx",
                    API_USE_SOURCE,
                    f"src/typed/news/markup/Latest.hx:{API_USE_LINE}:",
                    "WPHX7702: `typed.news.markup.Latest` uses `wordpresshx.api.Posts`, which reads WordPress, but code in the markup "
                    "package only renders the values it is given",
                    "WPHX7702",
                ),
                (
                    "src/typed/news/markup/Day.hx",
                    DATE_USE_SOURCE,
                    f"src/typed/news/markup/Day.hx:{DATE_USE_LINE}:",
                    "wordpresshx.api.PostDate has no field formatDate",
                    "WPHX2002",
                    "a field `day: post.date.formatDate()` in the record that it returns",
                ),
                (
                    "src/typed/news/Site.hx",
                    CROSS_LANE_SITE_SOURCE,
                    f"src/typed/news/Site.hx:{CROSS_LANE_LINE}:",
                    "WPHX7701: `typed.news.Site` uses `typed.news.markup.TitleBadge` of the markup package `typed.news.markup`, which "
                    "the plugin's other code cannot use",
                    "WPHX7701",
                ),
                (
                    "src/typed/news/markup/TitleBadge.hx",
                    badge_source.replace(IFDEF_FROM, IFDEF_TO),
                    f"src/typed/news/markup/TitleBadge.hx:{IFDEF_LINE}:",
                    SIGNATURE_MISMATCH.format(method="decorate"),
                    "WPHX7005",
                ),
                (
                    SHADOW_PATH,
                    SHADOW_SOURCE,
                    SHADOW_PATH,
                    "project module wordpress.hx.hxx._internal.ServerHxxLowerer is in a package or has a name that the WordPressHx SDK",
                    "WPHX3602",
                ),
                # Haxe prefers a project class path to the standard library, which the lowering macros use.
                (
                    "src/StringTools.hx",
                    "class StringTools {}\n",
                    "src/StringTools.hx",
                    "project module StringTools is in a package or has a name that the WordPressHx SDK",
                    "WPHX3602",
                ),
            ],
            lambda copy, case: expect_typing_failure(runtime, copy, *case),
        )
        runtime.no_write += len(refused)
        unsupported, api_use, _, cross_lane, drift, shadow, _ = refused
        # The refusal is the first error, and reflaxe.php reports nothing after it.
        assert api_use.splitlines()[0].startswith(f"src/typed/news/markup/Latest.hx:{API_USE_LINE}: characters 16-40 : "), api_use
        assert "reflaxe.php supports only" not in api_use, api_use
        private_classes = check_mixed(runtime, first)
        assert output_snapshot(first) == before_replay, "restoring the markup-only plugin changed its output"

        shop_plugin = shop / "build/wordpress/typed-shop"
        shop_badge = (shop_plugin / BADGE_PATH.replace("4_news", "4_shop")).read_text()
        assert shop_badge.startswith("<?php\n\ndeclare(strict_types=1);\n\nnamespace Typed\\Shop\\Markup;\n\n"), shop_badge
        # The same Haxe helper class, in each plugin's own namespace.
        assert (shop_plugin / HTML_PATH).read_text() == (plugin / HTML_PATH).read_text().replace("Typed\\News", "Typed\\Shop")
        check_mbstring(shop_plugin, plugin)

        wordpress = subprocess.run(
            ["bash", str(ROOT / "scripts/scaffold/test-plugin-markup-wordpress.sh"), str(plugin), str(shop_plugin)],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
        )
        wordpress_summary = json.loads(wordpress.stdout.splitlines()[-1])
        assert wordpress_summary["outcome"] == "passed"
        return {
            "schema": "wordpress-hx.plugin-markup-summary.v1",
            "freshTreeReplay": "byte-identical",
            "markupPrelude": "byte-identical",
            "buildReplay": "no-op-byte-identical",
            "unsupportedMarkup": unsupported.splitlines()[0],
            "crossLane": cross_lane.splitlines()[0],
            "apiInMarkup": api_use.splitlines()[0],
            "signatureDrift": drift.splitlines()[0],
            "sdkShadow": shadow.splitlines()[0],
            "mixedPrivateClasses": private_classes,
            "noWriteAssertions": runtime.no_write,
            "wordpress": wordpress_summary,
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-markup.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
