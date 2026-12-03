#!/usr/bin/env python3
"""Build a scaffolded plugin with one Haxe dynamic block through `wphx build`.

The project declares the block once, in `<package>.editor.Editor`, with
`DynamicBlock.register`, which names the server function
`typed.cards.markup.CardView.render`. One `wphx build` must type the editor
entry with Genes, compile the markup package through reflaxe.php, check the
render function there, write `block.json`, bundle `editor.js`, and register
the block from the plugin's generated PHP with a render adapter as its
`render_callback`. The test checks:

- the plugin file inventory, that `dist/typed-cards.zip` holds exactly
  those files with the published bytes, `block.json` against the hand-written
  packages/cli/test/plugin-dynamic-block/expected/block.json, the
  `editor.asset.php` dependencies, and that no server code reached
  `editor.js`;
- the render adapter, the loader, and the markup class against the goldens
  reviewed by hand in packages/cli/test/plugin-dynamic-block/expected;
- a render function that does not return ServerMarkup, one whose parameter
  types differ from the attributes, one whose parameters are in another
  order, one renamed with @:native next to a String helper that takes its PHP
  name, and a render reference outside the markup package fail during Haxe
  typing at the authored position and change no output;
- a hook callback whose adapter method would take the render adapter's PHP
  name fails as WPHX3506, not as an internal error, and changes no output.

`test-plugin-blocks.py` calls `build` and installs the plugin in the same
WordPress 7.0 site as the static block plugins
(test-plugin-blocks-wordpress.sh --dynamic). The Gutenberg lane checks the
other DynamicBlock.register errors, including a second block
(packages/gutenberg/scripts/test-static-block.sh).
"""

from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from importlib import import_module  # noqa: E402

plugin_production = import_module("test-plugin-production")
Runtime = plugin_production.Runtime
output_snapshot = plugin_production.output_snapshot
assert_public_plugin_permissions = plugin_production.assert_public_plugin_permissions

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-dynamic-block"
SLUG = "typed-cards"
BLOCK = "typed-cards/card"
CARD_VIEW_PATH = "includes/markup/modules/5_typed/5_cards/6_markup/8_CardView/8_CardView.php"
BLOCK_FILES = ("block.json", "editor.asset.php", "editor.js")

RENDER_FROM = "\tpublic static function render(title:String, count:Int, highlighted:Bool):ServerMarkup {\n"
MISMATCH = (
    "The dynamic block typed-cards/card renders with "
    "typed.cards.markup.CardView.render(title:String, count:Int, highlighted:Bool):ServerMarkup, "
    "but reflaxe.php compiles typed.cards.markup.CardView.render as "
)
RENDER_RULE = "takes one parameter per attribute, with the attribute's name and type, in the order the attribute class declares them"

# case: (file below src/typed/cards, (old, new) edit, diagnostic, text that starts the error line in the edited file)
NEGATIVE_CASES: dict[str, tuple[str, tuple[str, str], str, str]] = {
    # The adapter returns the render function's result to WordPress unchanged,
    # so a render function that returns a plain String could return raw input.
    "render returns String": (
        "markup/CardView.hx",
        (
            RENDER_FROM,
            "\tpublic static function render(title:String, count:Int, highlighted:Bool):String {\n\t\treturn title;\n\t}\n\n"
            + RENDER_FROM.replace("function render(", "function markup("),
        ),
        MISMATCH,
        "\tpublic static function render(",
    ),
    # count is an Int attribute; the adapter passes the render function an int.
    "parameter type differs from the attribute": (
        "markup/CardView.hx",
        (RENDER_FROM, RENDER_FROM.replace("count:Int", "count:String")),
        MISMATCH,
        "\tpublic static function render(",
    ),
    # Adding, renaming, or reordering an attribute without updating render.
    "parameters in another order than the attributes": (
        "markup/CardView.hx",
        (RENDER_FROM, RENDER_FROM.replace("count:Int, highlighted:Bool", "highlighted:Bool, count:Int")),
        MISMATCH,
        "\tpublic static function render(",
    ),
    # @:native would make the PHP method the adapter calls differ from the
    # checked Haxe method: here a String helper takes the PHP name render.
    "render renamed with @:native": (
        "markup/CardView.hx",
        (
            RENDER_FROM,
            '\t@:native("render") public static function raw(title:String):String {\n\t\treturn title;\n\t}\n\n'
            + RENDER_FROM.replace("\tpublic static", '\t@:native("view") public static'),
        ),
        "is not a method of a primary, non-extern, non-generic class without @:native",
        '\t@:native("view") public static function render(',
    ),
    # Only the markup package compiles through reflaxe.php with escaping server HXX.
    "render outside the markup package": (
        "editor/Editor.hx",
        ("render: typed.cards.markup.CardView.render", "render: typed.cards.editor.Card.edit"),
        "WPX6122: render must name a function in the package typed.cards.markup by its full path",
        "render: typed.cards.editor.Card.edit",
    ),
}


# A markup hook callback whose PHP adapter method takes the render adapter's name.
COLLIDING_SITE = """package typed.cards;

import typed.cards.markup.CardView;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, CardView.renderCard)]});
}
"""
COLLIDING_CALLBACK = (
    "\tpublic static function renderCard(title:String):ServerMarkup {\n\t\treturn <span>{title}</span>;\n\t}\n\n"
)


def install(project: Path) -> None:
    """The fixture's editor entry and markup package; the scaffold's Site stays `WordPress.plugin()`."""
    for directory in ("editor", "markup"):
        target = project / "src/typed/cards" / directory
        target.mkdir(parents=True)
        for source in sorted((FIXTURE / directory).glob("*.hx")):
            shutil.copyfile(source, target / source.name)


def diagnostic(documents: list[dict[str, object]]) -> dict[str, object]:
    return next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]


def expect_typing_failure(runtime: Runtime, project: Path, case: str) -> str:
    relative, (old, new), expected, locate = NEGATIVE_CASES[case]
    path = project / "src/typed/cards" / relative
    good = path.read_text()
    assert good.count(old) == 1, case
    edited = good.replace(old, new, 1)
    line = edited[: edited.index(locate)].count("\n") + 1
    path.write_text(edited)
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=6))
    finally:
        path.write_text(good)
    assert failure["code"] == "WPHX2002", (case, failure)
    message = str(failure["message"])
    assert expected in message, (case, message)
    assert f"src/typed/cards/{relative}:{line}:" in message, (case, message)
    if relative.startswith("markup/") and "@:native" not in case:
        assert RENDER_RULE in message, (case, message)
    assert str(project) not in message and "/Users/" not in message, (case, message)
    assert output_snapshot(project) == before, f"{case} changed the generated output"
    runtime.no_write += 1
    return message.splitlines()[0]


def expect_adapter_name_collision(runtime: Runtime, project: Path) -> str:
    """A hook callback named like the render adapter fails clearly instead of as an internal error."""
    site = project / "src/typed/cards/Site.hx"
    view = project / "src/typed/cards/markup/CardView.hx"
    good_site, good_view = site.read_text(), view.read_text()
    assert good_view.count(RENDER_FROM) == 1
    site.write_text(COLLIDING_SITE)
    view.write_text(good_view.replace(RENDER_FROM, COLLIDING_CALLBACK + RENDER_FROM, 1))
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=6))
    finally:
        site.write_text(good_site)
        view.write_text(good_view)
    assert failure["code"] == "WPHX3506", failure
    assert "the render adapter renderCard of the plugin's dynamic block has the same PHP name as another adapter method" in str(failure["message"])
    assert output_snapshot(project) == before, "the name collision changed the generated output"
    runtime.no_write += 1
    return str(failure["code"])


def build(runtime: Runtime, evidence: Path) -> dict[str, object]:
    """Build the dynamic block plugin, check it, and return what the WordPress lane needs."""
    expected_metadata = json.loads((FIXTURE / "expected/block.json").read_text())
    expected_asset = json.loads((FIXTURE / "expected/editor-asset.json").read_text())
    parent = evidence / "dynamic"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    install(project)

    documents = runtime.command(project, "build")
    assert any(value.get("event") == "build-published" for value in documents)
    stages = {
        value["stage"]: value["status"] for value in documents if value.get("event") in ("stage-completed", "stage-skipped")
    }
    assert stages["browser-emission"] == "passed" and stages["asset-build"] == "passed", stages

    plugin = project / "build/wordpress" / SLUG
    plugin_files = [
        f"{SLUG}.php",
        "includes/Bootstrap.php",
        "includes/PrivateBridge.php",
        "includes/autoload.php",
        "includes/register-adapters.php",
        CARD_VIEW_PATH,
        *[f"blocks/card/{name}" for name in BLOCK_FILES],
    ]
    assert sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()) == sorted(plugin_files)
    assert_public_plugin_permissions(plugin)
    blocks = import_module("test-plugin-blocks")
    zip_entries = blocks.assert_package_holds(project, SLUG, plugin_files)

    metadata_bytes = (plugin / "blocks/card/block.json").read_bytes()
    assert json.loads(metadata_bytes) == expected_metadata, metadata_bytes
    assert metadata_bytes == (json.dumps(expected_metadata, sort_keys=True, separators=(",", ":")) + "\n").encode()
    dependencies, version = blocks.parse_asset(plugin / "blocks/card/editor.asset.php")
    assert dependencies == expected_asset["dependencies"], dependencies
    script = (plugin / "blocks/card/editor.js").read_text()
    assert '"typed-cards/card"' in script and "window.wp.blocks" in script, "bundle does not register the block"
    # The editor entry names the render function but never compiles it.
    for server_name in ("CardView", "ServerMarkup", "esc_html"):
        assert server_name not in script, f"server code reached editor.js: {server_name}"

    for name, relative in (
        ("PrivateBridge.php", "includes/PrivateBridge.php"),
        ("CardView.php", CARD_VIEW_PATH),
    ):
        actual = (plugin / relative).read_text()
        assert actual == (FIXTURE / "expected" / name).read_text(), f"{relative} differs from the reviewed golden {name}:\n{actual}"
    assert (plugin / "includes/register-adapters.php").read_text() == (
        "<?php\n\ndeclare(strict_types=1);\n\n"
        "\\add_action( 'init', array( \\Typed\\Cards\\PrivateBridge::class, 'registerBlocks' ), 10, 0 );\n"
    )
    assert (plugin / "includes/autoload.php").read_text() == (
        "<?php\n\ndeclare(strict_types=1);\n\n"
        f"require_once __DIR__ . '/{CARD_VIEW_PATH.removeprefix('includes/')}';\n"
        "require_once __DIR__ . '/Bootstrap.php';\n"
        "require_once __DIR__ . '/PrivateBridge.php';\n"
        "require_once __DIR__ . '/register-adapters.php';\n"
    )
    emission = json.loads((project / "build/wordpress/.wphx/plugin-emission.json").read_text())
    assert emission["blocks"] == [{"directory": "blocks/card", "name": BLOCK}], emission["blocks"]
    assert emission["privateRuntime"] is None and emission["markup"]["package"] == "typed.cards.markup", emission
    quality = json.loads((project / "build/wordpress/.wphx/php-quality.json").read_text())
    assert quality["checks"]["publicPhpFileCount"] == 6 and quality["checks"]["privatePhpFileCount"] == 0, quality["checks"]

    negatives = {case: expect_typing_failure(runtime, project, case) for case in NEGATIVE_CASES}
    negatives["render adapter name taken by a hook callback"] = expect_adapter_name_collision(runtime, project)
    return {
        "plugin": plugin,
        "slug": SLUG,
        "block": BLOCK,
        "version": version,
        "dependencies": dependencies,
        "summary": {"negativeCases": negatives, "editorDependencies": dependencies, "zipEntries": zip_entries},
    }
