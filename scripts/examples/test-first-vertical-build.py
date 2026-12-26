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
  hand;
- a project macro that rewrites the latest recipes block's loader in the
  plan, a render function that the reflaxe.php compile types otherwise
  than the stock compile, and a render function with two elements at the top
  of its markup, each fail the build at a stated place and change nothing it
  published.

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

sys.path.insert(0, str(ROOT / "packages/cli/scripts"))

plugin_production = import_module("test-plugin-production")
plugin_blocks = import_module("test-plugin-blocks")
display_requests = import_module("test-display-requests")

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
    "third-party-licenses.txt",
)

# Hand-written: the projects whose code is in the plugin besides the author's own, with the first words of each
# license text. The private runtime and the markup classes have parts of Haxe's library, editor.js has parts of Genes
# and webpack's module loader, and WordPressHx writes the adapters.
EXPECTED_LICENSES = {
    "Haxe, standard library": ("MIT", "The MIT License\n\nCopyright (C)2005-2016 Haxe Foundation\n"),
    "Genes": ("MIT", "MIT License\n\nCopyright (c) 2019 Ben Merckx\n"),
    "webpack": ("MIT", "Copyright JS Foundation and other contributors\n"),
    "WordPressHx": ("GPL-2.0-or-later", "GNU GENERAL PUBLIC LICENSE\n                       Version 2, June 1991\n"),
}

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
# RecipeEditor uses BlockProps and PlainText (wp-block-editor), Button and
# ToggleControl (wp-components), and tr and trn (__, _n and sprintf of wp-i18n);
# @wordpress/scripts compiles the TSX with the automatic React JSX runtime
# (react-jsx-runtime).
EXPECTED_DEPENDENCIES = ["react-jsx-runtime", "wp-block-editor", "wp-blocks", "wp-components", "wp-i18n"]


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


# Test-only project macro that rewrites the plan after the SDK wrote it. The
# editor compile types Site too, and writes no plan.
TAMPER_MACRO = """package recipe.cards;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Field;
import sys.io.File;
#end

final class Tamper {
\t#if macro
\tpublic static function install(from:String, to:String):Array<Field> {
\t\tContext.onGenerate(_ -> {
\t\t\tfinal path = Context.definedValue("wordpress-hx-plan-output");
\t\t\tif (path == null) {
\t\t\t\treturn;
\t\t\t}
\t\t\tfinal plan = File.getContent(path);
\t\t\tif (plan.indexOf(from) < 0) {
\t\t\t\tContext.error("tamper target is missing from the plan", Context.currentPos());
\t\t\t}
\t\t\tFile.saveContent(path, StringTools.replace(plan, from, to));
\t\t});
\t\treturn Context.getBuildFields();
\t}
\t#end
}
"""

# (text in the SDK-written plan, replacement, expected WPHX3301 message): the
# plan reader rechecks a loader as the macro checked it (PluginPlanReader.checkLoader).
LOADER_TAMPERING = (
    # A loader in the markup package would run in the public PHP, which cannot read WordPress.
    (
        '"attributesName":"block","className":"recipe.cards.Kitchen"',
        '"attributesName":"block","className":"recipe.cards.markup.Kitchen"',
        "plugin block recipe-cards/latest-recipes loader is not a closed Haxe static method identity outside the markup package",
    ),
    # A field that is an Array inside a record of the result: reflaxe.php takes flat records only.
    (
        '"parameter":"posts","result":{"items":[{"name":"id","type":"Int"}',
        '"parameter":"posts","result":{"items":[{"name":"id","type":{"items":"Int"}}',
        "plugin block recipe-cards/latest-recipes loader result cannot reach markup: field id of a record is a record or "
        "an Array, and a record holds String, Int, Bool, and enum abstract values",
    ),
)

# The render function as the reflaxe.php compile would type it after a
# conditional-compilation edit: a post title as ServerMarkup, which markup
# prints without escaping. The stock compile still sees Array<Post>.
RENDER_SIGNATURE = "public static function render(block:LatestRecipes, posts:Array<Post>):ServerMarkup {"
DRIFTED_RENDER_SIGNATURE = (
    "public static function render(block:LatestRecipes, "
    "posts:#if reflaxe_php_library Array<{final title:ServerMarkup;}> #else Array<Post> #end):ServerMarkup {"
)
DRIFT_MESSAGE = (
    "WPHX7501: Markup function `recipe.cards.markup.LatestRecipesList.render` parameter `posts` item field `title` has "
    "type `ServerMarkup`, which markup would print without escaping it again. Fix: Change `ServerMarkup` to "
    "`String`."
)

# A render function whose markup has two elements at the top: the block wrapper
# attributes would have no single root to go on (BlockWrapperRoot).
ROOT_FROM = ('return <section class="latest-recipes">', "</section>;")
ROOT_TO = ('return <><p class="latest-recipes__lead">New</p><section class="latest-recipes">', "</section></>;")
ROOT_MESSAGE = (
    "WPHX7401: `recipe.cards.markup.LatestRecipesList.render` returns 2 elements at the top of its markup here, but the "
    "dynamic block `recipe-cards/latest-recipes` needs one element at the top to carry its wrapper attributes"
)


def reject_loader_rewrites(runtime: plugin_production.Runtime, project: Path) -> None:
    """A rewritten loader fails in the plan reader; a drifted render function, and one without a single root element, in the reflaxe.php compile; none publishes."""
    site = project / "src/recipe/cards/Site.hx"
    view = project / "src/recipe/cards/markup/LatestRecipesList.hx"
    tamper = project / "src/recipe/cards/Tamper.hx"
    good_site = site.read_text()
    good_view = view.read_text()
    before = plugin_production.output_snapshot(project)
    tamper.write_text(TAMPER_MACRO)
    try:
        for original, replacement, message in LOADER_TAMPERING:
            tampered = good_site.replace(
                "final class Site {", f"@:build(recipe.cards.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{"
            )
            assert tampered != good_site
            site.write_text(tampered)
            documents = runtime.command(project, "build", expected=6)
            diagnostic = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
            assert (diagnostic["code"], diagnostic["message"]) == ("WPHX3301", message), diagnostic
            assert plugin_production.output_snapshot(project) == before
    finally:
        tamper.unlink()
        site.write_text(good_site)
    assert good_view.count(RENDER_SIGNATURE) == 1
    view.write_text(good_view.replace(RENDER_SIGNATURE, DRIFTED_RENDER_SIGNATURE))
    try:
        documents = runtime.command(project, "build", expected=6)
        diagnostic = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
        text = str(diagnostic["message"])
        line = good_view[: good_view.index(RENDER_SIGNATURE)].count("\n") + 1
        assert diagnostic["code"] == "WPHX7501", diagnostic
        assert f"src/recipe/cards/markup/LatestRecipesList.hx:{line}:" in text and DRIFT_MESSAGE in text, text
        assert plugin_production.output_snapshot(project) == before
    finally:
        view.write_text(good_view)
    two_roots = good_view
    for original, replacement in zip(ROOT_FROM, ROOT_TO):
        assert two_roots.count(original) == 1, original
        two_roots = two_roots.replace(original, replacement)
    view.write_text(two_roots)
    try:
        documents = runtime.command(project, "build", expected=6)
        diagnostic = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
        text = str(diagnostic["message"])
        line = good_view[: good_view.index(ROOT_FROM[0])].count("\n") + 1
        # The block wrapper rule's own code (PluginErrors.BlockRootNotOneElement), in place of the compile's WPHX2002.
        assert diagnostic["code"] == "WPHX7401", diagnostic
        assert f"src/recipe/cards/markup/LatestRecipesList.hx:{line}:" in text and ROOT_MESSAGE in text, text
        assert plugin_production.output_snapshot(project) == before
    finally:
        view.write_text(good_view)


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
    plugin_production.assert_license_file(plugin, "Recipe Cards", EXPECTED_LICENSES)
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
    check_editor_configuration(project)
    reject_loader_rewrites(runtime, project)
    return {
        "project": project,
        "plugin": plugin,
        "package": project / "dist" / f"{SLUG}.zip",
        "version": version,
        "summary": {"zipEntries": entries, "privateRuntimeClasses": len(runtime_classes)},
    }


def check_editor_configuration(project: Path) -> None:
    """
    Ask Haxe about Recipe Cards as an editor does, through each configuration that `wphx build` wrote (IdeConfiguration),
    and only through it: the JSON-RPC requests of the VS Code Haxe extension, as test-display-requests.py sends them.
    Every expected answer is written by hand from the example's source.
    """
    # The language server names files by the path it runs Haxe in; macOS reaches temporary directories through a link.
    project = project.resolve()
    requests = display_requests.Requests()
    compile_with = display_requests.Compile
    site = project / "src/recipe/cards/Site.hx"
    editor = project / "src/recipe/cards/editor/RecipeEditor.hx"
    markup = project / "src/recipe/cards/markup/RecipeCard.hx"
    server = compile_with("haxe", lambda retype: [".wphx/runtime/ide/server.hxml"], project, site)
    site_source = site.read_text()
    entry = "Hook.filter(Hooks.theTitle, Kitchen.labelRecipe)"
    requests.hover(server, "server configuration: hover on a hook callback", site_source.index(entry) + entry.index("labelRecipe") + 3, ("labelRecipe", "(title:String) -> String"))
    result, output = requests.rpc(server, "display/diagnostics")
    hints = None if result is None else [(item["kind"], item["range"]["start"]["line"] + 1) for entry_file in result for item in entry_file["diagnostics"]]
    # Known: Haxe's unused-import hint (kind 0) on `import recipe.cards.editor.*;`, which only the editor compile uses (wordpresshx-uie).
    requests.expect("server configuration: diagnostics find no error", hints, [(0, site_source.splitlines().index("import recipe.cards.editor.*;") + 1)], output)
    # Kitchen.open, the init action's callback, takes no parameters: PluginErrors.FilteredValueMissing.
    broken = site_source.replace(entry, "Hook.filter(Hooks.theTitle, Kitchen.open)")
    actual, output = requests.first_error(server, broken)
    requests.expect(
        "server configuration: diagnostics of a filter callback without the filtered value",
        actual,
        (
            "src/recipe/cards/Site.hx",
            site_source[: site_source.index(entry)].count("\n") + 1,
            "Kitchen.open",
            "WPHX7117: `Hook.filter` callback `recipe.cards.Kitchen.open` takes no parameters, but `the_title` passes the filtered value "
            "`title:String` first. Fix: Add `title:String` as the first parameter of `recipe.cards.Kitchen.open`.",
        ),
        output,
    )

    editor_compile = compile_with("haxe", lambda retype: [".wphx/runtime/ide/editor.hxml"], project, editor)
    editor_source = editor.read_text()
    requests.hover(
        editor_compile,
        "editor configuration: hover on a block view's props",
        editor_source.index("props.attributes;") + 2,
        ("props", "wordpress.hx.gutenberg.block.EditProps<recipe.cards.Recipe>"),
    )
    result, output = requests.rpc(editor_compile, "display/diagnostics")
    requests.expect("editor configuration: diagnostics find nothing in a block view", result, [], output)

    markup_compile = compile_with("haxe", lambda retype: [".wphx/runtime/ide/markup.hxml"], project, markup)
    markup_source = markup.read_text()
    requests.hover(
        markup_compile, "markup configuration: hover on a render function's settings", markup_source.index("settings:CardSettings") + 3, ("settings", "recipe.cards.CardSettings")
    )
    result, output = requests.rpc(markup_compile, "display/diagnostics")
    requests.expect("markup configuration: diagnostics find nothing in a render function", result, [], output)
    dish = "{recipe.dish}</h2>"
    actual, output = requests.first_error(markup_compile, markup_source.replace(dish, "{recipe.dishName}</h2>"))
    requests.expect(
        "markup configuration: diagnostics of a field that Recipe does not have",
        actual,
        ("src/recipe/cards/markup/RecipeCard.hx", markup_source[: markup_source.index(dish)].count("\n") + 1, "dishName", "recipe.cards.Recipe has no field dishName"),
        output,
    )
    if requests.failures:
        raise AssertionError("Recipe Cards' editor configuration:\n" + "\n".join(requests.failures))


# A block in another namespace than the plugin slug, as a plugin may name its
# blocks; block.json must still name the slug as its textdomain.
VARIANT_BLOCK = "acme-kitchen/recipe"


def build_namespace_variant(cli: Path, scratch: Path) -> Path:
    """Recipe Cards with its block named acme-kitchen/recipe: block.json names the slug, recipe-cards, as its textdomain.

    WordPress gives a block's editor script the translations of block.json's
    textdomain (register_block_script_handle), and tr and trn translate with
    the slug, so the two must agree whatever the block's namespace. Returns
    the ZIP, which test-first-vertical.py installs to read the edit view in
    German.
    """
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    project = copy_source(scratch)
    site = project / "src/recipe/cards/Site.hx"
    source = site.read_text()
    marker = "\t\t\tBlocks.dynamicBlock(Recipe, {\n"
    assert source.count(marker) == 1, source
    site.write_text(source.replace(marker, marker + f'\t\t\t\tname: "{VARIANT_BLOCK}",\n'))
    documents = runtime.command(project, "build")
    assert any(value.get("event") == "build-published" for value in documents), documents
    plugin = project / "build/wordpress" / SLUG
    metadata = json.loads((plugin / "blocks/recipe/block.json").read_text())
    assert (metadata["name"], metadata["textdomain"]) == (VARIANT_BLOCK, SLUG), metadata
    script = (plugin / "editor/editor.js").read_text()
    assert f'"Dish","{SLUG}")' in script, "the edit view does not translate with the plugin slug"
    return project / "dist" / f"{SLUG}.zip"


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-first-vertical-build.py <packages/cli/build/wphx.js>")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-first-vertical-") as raw:
        result = build(Path(sys.argv[1]), Path(raw))
    print(json.dumps({"check": "wordpresshx-first-vertical-build-v1", **result["summary"], "outcome": "passed"}, sort_keys=True))


if __name__ == "__main__":
    main()
