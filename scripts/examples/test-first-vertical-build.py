#!/usr/bin/env python3
"""Build the committed examples/first-vertical plugin with `wphx build`.

The example is a complete wphx plugin project: Recipe Cards, slug
recipe-cards. This test copies its committed source (the files Git tracks or
would track, so local build output and ignored files stay out) to a
temporary directory and runs the documented command there, `wphx build`,
with the wphx entry given as the first argument (packages/cli/build/wphx.js,
which `npm --prefix packages/cli run build` writes). It checks:

- the build publishes, and its browser and asset stages run, because the
  example declares a block;
- dist/recipe-cards.zip holds one recipe-cards/ folder with exactly the files
  listed below by hand, plus the compiled private runtime classes, which
  include the example's Kitchen class, and every file has the bytes of the
  published plugin folder;
- block.json and the editor script's dependencies and handle match what the
  example's Site.hx, Recipe.hx and RecipeEditor.hx declare, written here by
  hand.

test-first-vertical.py calls `build` and then installs the same ZIP in
WordPress 7.0; scripts/examples/test-first-vertical.sh runs both.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/scaffold"))

plugin_production = import_module("test-plugin-production")
plugin_blocks = import_module("test-plugin-blocks")

EXAMPLE = Path("examples/first-vertical")
SLUG = "recipe-cards"

# Hand-written: the plugin files besides the private runtime classes. The main
# file carries the plugin header; uninstall.php deletes the two settings
# options when the plugin is deleted; includes/ holds the loader, the file
# that starts the private runtime (runtime.php), the generated adapters and
# the markup classes that reflaxe.php compiles from markup/RecipeCard.hx,
# markup/SettingsIntro.hx and markup/LatestRecipesList.hx (each path spells every package segment and the
# class name with its length), and reflaxe.php's String runtime, whose UTF-8
# length the footer test in RecipeCard.render calls;
# blocks/recipe/ and blocks/latest-recipes/ hold the blocks' block.json; editor/ holds the plugin's one
# editor script and its dependency file; private/wordpresshx/ holds the
# private runtime's class map and inventory.
EXPECTED_FILES = (
    f"{SLUG}.php",
    "uninstall.php",
    "includes/Bootstrap.php",
    "includes/PrivateBridge.php",
    "includes/autoload.php",
    "includes/register-adapters.php",
    "includes/runtime.php",
    "includes/markup/modules/6_recipe/5_cards/6_markup/10_RecipeCard/10_RecipeCard.php",
    "includes/markup/modules/6_recipe/5_cards/6_markup/13_SettingsIntro/13_SettingsIntro.php",
    "includes/markup/modules/6_recipe/5_cards/6_markup/17_LatestRecipesList/17_LatestRecipesList.php",
    "includes/markup/runtime/ReflaxePhpStringRuntime.php",
    "blocks/recipe/block.json",
    "blocks/latest-recipes/block.json",
    "editor/editor.asset.php",
    "editor/editor.js",
    "private/wordpresshx/classmap.php",
    "private/wordpresshx/runtime-manifest.v2.json",
)

# Hand-written from the block in Site.hx and the attributes class Recipe.hx;
# every block.json of a plugin names the plugin's one editor script.
EXPECTED_BLOCK = {
    "$schema": "https://schemas.wp.org/trunk/block.json",
    "apiVersion": 3,
    "name": "recipe-cards/recipe",
    "title": "Recipe card",
    "category": "widgets",
    "description": "A recipe card that the server renders from the dish, the cooking time and the vegetarian flag.",
    "icon": "carrot",
    "textdomain": SLUG,
    "attributes": {
        "dish": {"type": "string", "default": "Untitled dish"},
        "minutes": {"type": "integer", "default": 30},
        "vegetarian": {"type": "boolean", "default": False},
    },
    "supports": {"html": False},
    "editorScript": "file:../../editor/editor.js",
}

# Hand-written from the second block in Site.hx and LatestRecipes.hx.
EXPECTED_LATEST_BLOCK = {
    "$schema": "https://schemas.wp.org/trunk/block.json",
    "apiVersion": 3,
    "name": "recipe-cards/latest-recipes",
    "title": "Latest recipes",
    "category": "widgets",
    "description": "The newest published recipes, newest first.",
    "icon": "list-view",
    "textdomain": SLUG,
    "attributes": {"count": {"type": "integer", "default": 3}},
    "supports": {"html": False},
    "editorScript": "file:../../editor/editor.js",
}

# Hand-written: the editor script calls registerBlockType (wp-blocks);
# RecipeEditor uses BlockProps and PlainText (wp-block-editor) and Button
# (wp-components); @wordpress/scripts compiles the TSX with the automatic
# React JSX runtime (react-jsx-runtime).
EXPECTED_DEPENDENCIES = ["react-jsx-runtime", "wp-block-editor", "wp-blocks", "wp-components"]


def canonical(value: object) -> str:
    return json.dumps(value, sort_keys=True)


def copy_source(destination: Path) -> Path:
    """Copy the example's tracked and untracked-but-not-ignored files, as a fresh clone would have them."""
    listed = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", EXAMPLE.as_posix()],
        check=True,
        capture_output=True,
    ).stdout.decode()
    files = [Path(name) for name in listed.split("\0") if name]
    assert EXAMPLE / "wordpress-hx.json" in files, files
    project = destination / EXAMPLE.name
    for name in files:
        target = project / name.relative_to(EXAMPLE)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, target)
    return project


def build(cli: Path, scratch: Path) -> dict[str, object]:
    """Build the example in `scratch` with `wphx build` and check its ZIP; return what a WordPress check needs.

    `cli` is the built wphx entry, with php-quality and browser-sdk beside it.
    """
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    project = copy_source(scratch)

    documents = runtime.command(project, "build")
    assert any(value.get("event") == "build-published" for value in documents), documents
    stages = {
        value["stage"]: value["status"] for value in documents if value.get("event") in ("stage-completed", "stage-skipped")
    }
    assert stages["browser-emission"] == "passed" and stages["asset-build"] == "passed", stages

    plugin = project / "build/wordpress" / SLUG
    published = sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file())
    runtime_directory = "private/wordpresshx/runtime/" + plugin_production.expected_private_prefix(SLUG)[0].replace(".", "/") + "/"
    runtime_classes = [path for path in published if path.startswith(runtime_directory)]
    assert runtime_directory + "recipe/cards/Kitchen.php" in runtime_classes, published
    # The adapter builds a CardSettings object for Kitchen.card with new.
    assert runtime_directory + "recipe/cards/CardSettings.php" in runtime_classes, published
    assert sorted(set(published) - set(runtime_classes)) == sorted(EXPECTED_FILES), published
    plugin_production.assert_public_plugin_permissions(plugin)
    # The ZIP holds exactly the published folder, byte for byte, below one recipe-cards/ folder.
    entries = plugin_blocks.assert_package_holds(project, SLUG, published)

    metadata = json.loads((plugin / "blocks/recipe/block.json").read_text())
    # Compared as canonical JSON text: Python's == takes False for 0 and 2.0 for 2.
    assert canonical(metadata) == canonical(EXPECTED_BLOCK), metadata
    latest = json.loads((plugin / "blocks/latest-recipes/block.json").read_text())
    assert canonical(latest) == canonical(EXPECTED_LATEST_BLOCK), latest
    # The loader takes a LatestRecipes object, which the adapter builds with new.
    assert runtime_directory + "recipe/cards/LatestRecipes.php" in runtime_classes, published
    dependencies, version = plugin_blocks.parse_asset(plugin / "editor/editor.asset.php", "wphx-recipe-cards-editor")
    assert dependencies == EXPECTED_DEPENDENCIES, dependencies
    return {
        "project": project,
        "plugin": plugin,
        "package": project / "dist" / f"{SLUG}.zip",
        "version": version,
        "summary": {"zipEntries": entries, "privateRuntimeClasses": len(runtime_classes)},
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-first-vertical-build.py <packages/cli/build/wphx.js>")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-first-vertical-") as raw:
        result = build(Path(sys.argv[1]), Path(raw))
    print(json.dumps({"check": "wordpresshx-first-vertical-build-v1", **result["summary"], "outcome": "passed"}, sort_keys=True))


if __name__ == "__main__":
    main()
