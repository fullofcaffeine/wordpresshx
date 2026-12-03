#!/usr/bin/env python3
"""Build scaffolded plugins whose markup package is server HXX, through `wphx build`.

A plugin's `<package>.markup` package is compiled through reflaxe.php with
server HXX into the plugin's public PHP, in the namespace `<plugin
namespace>\\Markup`. Its hook callbacks return ServerMarkup, which the
generated adapter returns to WordPress. The test checks:

- two fresh projects build byte-identical plugin trees and ZIPs, and a replay
  is an ownership no-op;
- the markup classes, the loader, and the adapter equal the goldens reviewed
  by hand in packages/cli/test/plugin-markup/expected;
- markup code that reflaxe.php does not compile, and stock code that calls
  the markup package, fail during Haxe typing at the authored position and
  change no output;
- a plugin with both stock callbacks (private runtime) and a markup callback
  loads the markup classes before its adapter, and the CLI refuses a plan that
  a project macro rewrote to break the markup-lane rules;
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
output_snapshot = plugin_production.output_snapshot
assert_public_plugin_permissions = plugin_production.assert_public_plugin_permissions

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-markup"
BADGE_PATH = "includes/markup/modules/5_typed/4_news/6_markup/10_TitleBadge/10_TitleBadge.php"
HTML_PATH = "includes/markup/modules/6_shared/4_Html/4_Html.php"
RUNTIME_PATH = "includes/markup/runtime/ReflaxePhpStringRuntime.php"

SITE_SOURCE = """package {package};

import {package}.markup.TitleBadge;
import wordpresshx.WordPress;

/** Haxe-owned plugin authority; identity and native PHP are derived. */
final class Site {{
\tpublic static final definition = WordPress.plugin({{hooks: [Hook.filter(Hooks.theTitle, TitleBadge.decorate)]}});
}}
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

# reflaxe.php does not compile String methods such as toUpperCase yet.
UNSUPPORTED_SOURCE = """package typed.news.markup;

final class Shout {
\tpublic static function shout(title:String):String {
\t\treturn title.toUpperCase();
\t}
}
"""
UNSUPPORTED_LINE = 5

# Stock Haxe code may not call the markup package (WordPress.markupLane).
CROSS_LANE_SITE_SOURCE = SITE_SOURCE.format(package="typed.news").replace(
    "}\n",
    "\n\tpublic static function plainBadge(title:String):String {\n"
    "\t\treturn Std.string(TitleBadge.decorate(title, 0));\n"
    "\t}\n}\n",
)
CROSS_LANE_LINE = 11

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
)
ABSOLUTE_PATH = re.compile(r"(?:^|[\s(\"'])/[A-Za-z0-9_.-]+/")


def install_markup(project: Path, package: str) -> None:
    """The fixture's markup package and shared helper, and a Site that registers the markup callback."""
    source = project / "src"
    markup = source / package.replace(".", "/") / "markup"
    markup.mkdir(parents=True)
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


def expect_typing_failure(runtime: Runtime, project: Path, path: Path, source: str, located: str, contains: str) -> str:
    """A Haxe error at the authored position, with no output change."""
    original = path.read_text() if path.exists() else None
    path.write_text(source)
    before = output_snapshot(project)
    failure = diagnostic(runtime.command(project, "build", expected=6))
    assert failure["code"] == "WPHX2002", failure
    message = str(failure["message"])
    assert located in message and contains in message, message
    assert str(project) not in message and ABSOLUTE_PATH.search(message) is None, message
    assert output_snapshot(project) == before, f"a failed build changed the output: {located}"
    runtime.no_write += 1
    if original is None:
        path.unlink()
    else:
        path.write_text(original)
    return message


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
        "\\add_filter( 'the_title', array( \\Typed\\News\\PrivateBridge::class, 'decorate' ), 10, 2 );\n"
    ), registrations


def check_mixed(runtime: Runtime, project: Path) -> list[str]:
    """Stock callbacks keep the private runtime; the loader requires the markup classes before the adapter."""
    site = project / "src/typed/news/Site.hx"
    original = site.read_text()
    site.write_text(MIXED_SITE_SOURCE)
    runtime.command(project, "build")
    plugin = project / "build/wordpress/typed-news"
    loader = (plugin / "includes/autoload.php").read_text()
    requires = [line for line in loader.splitlines() if line.startswith("require_once ")]
    assert requires[-6:] == [
        "require_once __DIR__ . '/markup/runtime/ReflaxePhpStringRuntime.php';",
        "require_once __DIR__ . '/markup/modules/6_shared/4_Html/4_Html.php';",
        "require_once __DIR__ . '/markup/modules/5_typed/4_news/6_markup/10_TitleBadge/10_TitleBadge.php';",
        "require_once __DIR__ . '/Bootstrap.php';",
        "require_once __DIR__ . '/PrivateBridge.php';",
        "require_once __DIR__ . '/register-adapters.php';",
    ], requires
    bridge = (plugin / "includes/PrivateBridge.php").read_text()
    assert "return \\Typed\\News\\Markup\\Hx_5_typed_4_news_6_markup_10_TitleBadge::decorate( $title, $postId );" in bridge, bridge
    prefix = plugin_production.expected_private_prefix("typed-news")[0].replace(".", "\\")
    assert f"return (string) \\{prefix}\\typed\\news\\Site::bracketTitle( $title );" in bridge, bridge
    emission = json.loads((project / "build/wordpress/.wphx/plugin-emission.json").read_text())
    assert emission["privateRuntime"]["privateClasses"] == [f"{prefix}\\typed\\news\\Site"], emission["privateRuntime"]
    assert emission["markup"]["classFileCount"] == 3, emission["markup"]
    assert not any("/markup/" in entry["path"] for entry in emission["files"] if entry["lane"] == "private-stock-haxe-runtime"), emission
    reject_tampered_plans(runtime, project)
    site.write_text(original)
    runtime.command(project, "build")
    return emission["privateRuntime"]["privateClasses"]


def reject_tampered_plans(runtime: Runtime, project: Path) -> None:
    """The CLI refuses a rewritten plan before it emits any PHP."""
    site = project / "src/typed/news/Site.hx"
    tamper = project / "src/typed/news/Tamper.hx"
    good = site.read_text()
    before = output_snapshot(project)
    tamper.write_text(plugin_production.TAMPER_MACRO)
    try:
        for original, replacement, message in MARKUP_PLAN_TAMPERING:
            tampered = good.replace(
                "final class Site {",
                f"@:build(typed.news.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{",
            )
            assert tampered != good
            site.write_text(tampered)
            failure = diagnostic(runtime.command(project, "build", expected=6))
            assert failure["code"] == "WPHX3301" and failure["message"] == message, failure
            assert output_snapshot(project) == before
            runtime.no_write += 1
    finally:
        tamper.unlink()
        site.write_text(good)


def run(shared_runtime: Path) -> dict[str, object]:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-plugin-markup-") as raw:
        evidence = Path(raw)
        runtime_root = plugin_blocks.private_runtime(shared_runtime, evidence)
        runtime = Runtime(runtime_root, exact_environment())
        first = scaffold(runtime, evidence, "first", "typed-news", "typed.news")
        second = scaffold(runtime, evidence, "second", "typed-news", "typed.news")
        for project in (first, second):
            documents = runtime.command(project, "build")
            assert any(value.get("event") == "build-published" for value in documents)
        assert output_snapshot(first) == output_snapshot(second), "two fresh builds differ"

        plugin = first / "build/wordpress/typed-news"
        assert sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()) == sorted(
            [
                "typed-news.php",
                "includes/Bootstrap.php",
                "includes/PrivateBridge.php",
                "includes/autoload.php",
                "includes/register-adapters.php",
                BADGE_PATH,
                HTML_PATH,
                RUNTIME_PATH,
            ]
        )
        assert_public_plugin_permissions(plugin)
        check_goldens(plugin)
        emission = json.loads((first / "build/wordpress/.wphx/plugin-emission.json").read_text())
        assert emission["schema"] == "wordpress-hx.plugin-emission.v4", emission["schema"]
        assert emission["privateRuntime"] is None and emission["runtimeHxxDependency"] is False
        assert emission["markup"] == {
            "classFileCount": 3,
            "compiler": "reflaxe.php",
            "namespace": "Typed\\News\\Markup",
            "package": "typed.news.markup",
        }, emission["markup"]
        lanes = {entry["path"]: entry["lane"] for entry in emission["files"]}
        assert all(lanes[path] == "public-markup" for path in (BADGE_PATH, HTML_PATH, RUNTIME_PATH)), lanes
        plan = json.loads((first / "build/wordpress/.wphx/plugin-plan.json").read_text())
        assert [hook["callback"]["className"] for hook in plan["hooks"]] == ["typed.news.markup.TitleBadge"], plan["hooks"]
        quality = json.loads((first / "build/wordpress/.wphx/php-quality.json").read_text())
        assert quality["checks"]["publicPhpFileCount"] == 8 and quality["checks"]["privatePhpFileCount"] == 0, quality["checks"]

        before_replay = output_snapshot(first)
        replay = runtime.command(first, "build")
        ownership = next(
            value for value in replay if value.get("event") == "stage-completed" and value.get("stage") == "ownership-publish"
        )
        assert ownership["payload"]["reason"] == "no-op"
        assert output_snapshot(first) == before_replay

        unsupported = expect_typing_failure(
            runtime,
            first,
            first / "src/typed/news/markup/Shout.hx",
            UNSUPPORTED_SOURCE,
            f"src/typed/news/markup/Shout.hx:{UNSUPPORTED_LINE}:",
            "reflaxe.php",
        )
        cross_lane = expect_typing_failure(
            runtime,
            first,
            first / "src/typed/news/Site.hx",
            CROSS_LANE_SITE_SOURCE,
            f"src/typed/news/Site.hx:{CROSS_LANE_LINE}:",
            "typed.news.Site uses typed.news.markup.TitleBadge, but the markup package typed.news.markup is compiled by reflaxe.php",
        )
        private_classes = check_mixed(runtime, first)
        assert output_snapshot(first) == before_replay, "restoring the markup-only plugin changed its output"

        shop = scaffold(runtime, evidence, "shop", "typed-shop", "typed.shop")
        runtime.command(shop, "build")
        shop_plugin = shop / "build/wordpress/typed-shop"
        shop_badge = (shop_plugin / BADGE_PATH.replace("4_news", "4_shop")).read_text()
        assert shop_badge.startswith("<?php\n\ndeclare(strict_types=1);\n\nnamespace Typed\\Shop\\Markup;\n\n"), shop_badge
        # The same Haxe helper class, in each plugin's own namespace.
        assert (shop_plugin / HTML_PATH).read_text() == (plugin / HTML_PATH).read_text().replace("Typed\\News", "Typed\\Shop")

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
            "buildReplay": "no-op-byte-identical",
            "unsupportedMarkup": unsupported.splitlines()[0],
            "crossLane": cross_lane.splitlines()[0],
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
