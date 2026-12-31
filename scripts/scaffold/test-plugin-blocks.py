#!/usr/bin/env python3
"""Build a scaffolded plugin with one Haxe static block through `wphx build`.

The project declares the block in `typed.news.Site`, with
`Blocks.staticBlock` in `WordPress.plugin({blocks: [...]})`. One `wphx build`
must type the editor views with Genes, write `block.json`, bundle the
plugin's editor script `editor/editor.js` with `@wordpress/scripts`, and
register the block from the plugin's generated PHP. The test checks:

- two fresh projects build byte-identical plugin trees and ZIPs, and a replay
  is an ownership no-op;
- dist/typed-news.zip holds exactly the published plugin folder, with the
  block's block.json and the plugin's editor/editor.js and
  editor/editor.asset.php, below one typed-news/ folder; so does the ZIP of
  the plugin with hooks, REST routes, a block, and a settings page;
- `block.json` equals the hand-written golden in
  packages/cli/test/plugin-blocks/expected/block.json;
- `editor.asset.php` has the exact dependency handles in
  packages/cli/test/plugin-blocks/expected/editor-asset.json, a content
  version, and the script handle wphx-typed-news-editor;
- statically wrong block declarations and block names outside the Gutenberg
  rule fail during Haxe typing at the authored position in Site.hx and change
  no output;
- undeclared environment (BROWSERSLIST, BABEL_ENV, NODE_ENV, ...) and a
  .browserslistrc above the CLI's temporary directory do not change the
  bundle;
- a bundle with a file the build does not publish (a split chunk) fails
  instead of shipping without it;
- a block view that pulls in wp-editor (a PluginSidebar), which WordPress
  refuses in the widgets editor where it loads every block's editor script,
  and one that imports @wordpress/notices, whose handle no catalog admits,
  fail as WPHX3504 with hand-written messages and change no output;
- the edge-case name typed-edge/my--note- (a double hyphen and a trailing
  hyphen, which WordPress and Gutenberg accept) builds and registers;
- hooks, a REST route, and a block generate one coherent PrivateBridge;
- WordPress 7.0 registers the block with the bundle's script, and the editor
  and public page show the saved markup (test-plugin-blocks-wordpress.sh);
- a plugin with a dynamic and a static block and two editor entries builds
  and checks as test-plugin-dynamic-block.py describes, and the same
  WordPress site registers both blocks from one block script, renders the
  dynamic one on the server, inserts, saves and renders both in the editor
  while the editor loads the block script and the editor extensions script
  once each, and loads only the block script in Appearance > Widgets, with
  no _doing_it_wrong() call (test-plugin-blocks-wordpress.sh --dynamic).
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
sys.path.insert(0, str(SCRIPT_DIRECTORY.parent / "lib"))

from importlib import import_module  # noqa: E402
from parallel_checks import run_checks  # noqa: E402

plugin_production = import_module("test-plugin-production")
Runtime = plugin_production.Runtime
exact_environment = plugin_production.exact_environment
output_snapshot = plugin_production.output_snapshot
assert_public_plugin_permissions = plugin_production.assert_public_plugin_permissions

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-blocks"
ASSET = re.compile(
    r"^<\?php return array\('dependencies' => array\((?P<deps>(?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), "
    r"'version' => '(?P<version>[0-9a-f]{20})', 'handle' => '(?P<handle>[a-z0-9-]+)'\);\n$"
)
# The plugin's one editor script and its dependency file, which every block.json names.
EDITOR_FILES = ("editor/editor.asset.php", "editor/editor.js")

GREETINGS_SOURCE = """package typed.news;

typedef Greeting = {
\tfinal message:String;
}

final class Greetings {
\tpublic static function greet(name:String):Greeting {
\t\treturn {message: "Hello, " + name + "!"};
\t}

\tpublic static function tagline(value:String):String {
\t\treturn value;
\t}
}
"""

NEWS_SETTINGS_SOURCE = """package typed.news;

/** The settings page's one setting, typed_news_tagline, labeled "Tagline". */
@:structInit final class NewsSettings {
\tpublic final tagline = "";
}
"""

# case: (edit applied to Site.hx, compiler diagnostic, source line of the error)
NEGATIVE_CASES: dict[str, tuple[tuple[str, str], str, int]] = {
    "missing title": (
        ('\t\t\t\ttitle: "Typed note",\n', ""),
        "WPX6110: missing required field title.",
        11,
    ),
    "untyped category": (
        ("category: Text,", 'category: "text",'),
        "WPX6027: block category must use wordpress.hx.gutenberg.block.BlockCategory",
        13,
    ),
    "unknown metadata": (
        ('\t\t\t\ticon: "edit",\n', '\t\t\t\ticon: "edit",\n\t\t\t\teditorScript: "file:./other.js",\n'),
        "WPX6110: unknown field editorScript.",
        16,
    ),
    # Gutenberg's registerBlockType and the block.json schema require
    # ^[a-z][a-z0-9-]*/[a-z][a-z0-9-]*$; WordPress's PHP registry also takes a
    # leading digit, but the editor would then refuse the block.
    "leading digit name": (
        ("Blocks.staticBlock(Note, {\n", 'Blocks.staticBlock(Note, {\n\t\t\t\tname: "typed-news/2note",\n'),
        "WPHX7405: `Blocks.staticBlock` name `typed-news/2note` has the part `2note`, which does not start with a "
        'lowercase letter. Fix: Name the block with `name: "typed-news/note"`.',
        12,
    ),
    "uppercase name": (
        ("Blocks.staticBlock(Note, {\n", 'Blocks.staticBlock(Note, {\n\t\t\t\tname: "typed-news/Note",\n'),
        "WPHX7405: `Blocks.staticBlock` name `typed-news/Note` has the character `N`. Fix: Name the block with "
        '`name: "typed-news/note"`.',
        12,
    ),
    # tr and trn translate with the plugin slug, and WordPress gives the block's
    # editor script the translations of block.json's textdomain.
    "foreign textdomain": (
        ("Blocks.staticBlock(Note, {\n", 'Blocks.staticBlock(Note, {\n\t\t\t\ttextdomain: "typed",\n'),
        "block textdomain must be the plugin slug typed-news",
        12,
    ),
    "save view as edit": (
        ("edit: NoteViews.edit,", "edit: NoteViews.save,"),
        "WPX6112: edit must accept wordpress.hx.gutenberg.block.EditProps<typed.news.editor.Note.Note>.",
        21,
    ),
}


def install_editor(project: Path, package: str = "typed.news") -> Path:
    """The fixture's Site.hx and editor views in `package`; returns Site.hx, where the block is declared."""
    root = project / "src" / package.replace(".", "/")
    editor = root / "editor"
    # wphx new plugin already wrote editor/import.hx.
    editor.mkdir(parents=True, exist_ok=True)
    for source in sorted((FIXTURE / "editor").glob("*.hx")):
        (editor / source.name).write_text(source.read_text().replace("typed.news", package))
    site = root / "Site.hx"
    site.write_text((FIXTURE / "Site.hx").read_text().replace("typed.news", package))
    return site


def published(documents: list[dict[str, object]]) -> bool:
    return any(value.get("event") == "build-published" for value in documents)


def diagnostic(documents: list[dict[str, object]]) -> dict[str, object]:
    return next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]


def check_environment(runtime_root: Path, evidence: Path, reference: Path) -> str:
    """Undeclared environment and a parent .browserslistrc must not change the bundle (ADR-016)."""
    parent = evidence / "environment"
    parent.mkdir()
    base = exact_environment()
    Runtime(runtime_root, base).scaffold(["new", "plugin", "typed-news", "--project", str(parent)])
    project = parent / "typed-news"
    install_editor(project)

    hostile = dict(base)
    hostile.update(
        {
            "BROWSERSLIST": "ie 11",
            "BROWSERSLIST_ENV": "legacy",
            "BABEL_ENV": "development",
            "NODE_ENV": "development",
            "WP_NO_EXTERNALS": "1",
        }
    )
    assert published(Runtime(runtime_root, hostile).command(project, "build"))
    assert output_snapshot(project) == output_snapshot(reference), "undeclared environment changed the build"

    # webpack searches upward from its working directory for a browserslist
    # config; the CLI works below TMPDIR, so put one above it.
    above = evidence / "browserslist-above"
    (above / "tmp").mkdir(parents=True)
    (above / ".browserslistrc").write_text("ie 11\n")
    shadowed = dict(base)
    shadowed["TMPDIR"] = str(above / "tmp")
    replay = Runtime(runtime_root, shadowed).command(project, "build")
    ownership = next(
        value for value in replay if value.get("event") == "stage-completed" and value.get("stage") == "ownership-publish"
    )
    assert ownership["payload"]["reason"] == "no-op", "a parent .browserslistrc changed the build"
    assert output_snapshot(project) == output_snapshot(reference)
    return "byte-identical"


def check_edge_name(runtime: Runtime, evidence: Path) -> Path:
    """A double hyphen and a trailing hyphen are valid block names in WordPress and Gutenberg."""
    parent = evidence / "edge"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", "typed-edge", "--project", str(parent)])
    project = parent / "typed-edge"
    entry = install_editor(project, "typed.edge")
    entry.write_text(entry.read_text().replace("Blocks.staticBlock(Note, {\n", 'Blocks.staticBlock(Note, {\n\t\t\t\tname: "typed-edge/my--note-",\n', 1))
    assert published(runtime.command(project, "build"))
    plugin = project / "build/wordpress/typed-edge"
    metadata = json.loads((plugin / "blocks/my--note-/block.json").read_text())
    assert metadata["name"] == "typed-edge/my--note-" and metadata["textdomain"] == "typed-edge", metadata
    assert {path.name for path in (plugin / "blocks/my--note-").iterdir()} == {"block.json"}
    assert all((plugin / name).is_file() for name in EDITOR_FILES)
    bridge = (plugin / "includes/PrivateBridge.php").read_text()
    assert "\t\t\\register_block_type( __DIR__ . '/../blocks/my--note-' );\n" in bridge, bridge
    return plugin


TR_IMPORT = ("import wordpress.hx.gutenberg.browser.BrowserNode;\n", "import wordpress.hx.gutenberg.browser.BrowserNode;\nimport wordpresshx.I18n.tr;\n")
SAVED_MESSAGE = '<p class="typed-note__message">{props.attributes.message}</p>'
# An earlier saved form of the note, for Blocks.deprecated: the same markup with a translated text.
OLD_SAVE = """
\tpublic static function oldSave(props:SaveProps<Note>):BrowserNode {
\t\treturn <aside {...BlockProps.save({className: "typed-note"})}>
\t\t\t<p class="typed-note__message">{tr("Old note")}</p>
\t\t</aside>;
\t}
"""
# case: (edits of NoteViews.hx, edits of Site.hx, start of the message, the text on the line the error names)
TRANSLATED_SAVES: dict[str, tuple[list[tuple[str, str]], list[tuple[str, str]], str, str]] = {
    "save view": (
        [TR_IMPORT, (SAVED_MESSAGE, '<p class="typed-note__message">{tr("Note")}</p>')],
        [],
        'The save view of `typed-news/note` translates `"Note"`; the saved HTML would hold the editor\'s language',
        '{tr("Note")}',
    ),
    "deprecated save": (
        [TR_IMPORT, ("\n\tpublic static function save(", OLD_SAVE + "\n\tpublic static function save(")],
        [(
            "\t\t\t\tsave: NoteViews.save\n",
            "\t\t\t\tsave: NoteViews.save,\n\t\t\t\tdeprecations: [\n\t\t\t\t\tBlocks.deprecated(Note, {version: \"0.9.0\", "
            "save: NoteViews.oldSave, migrate: (old:Note) -> old})\n\t\t\t\t]\n",
        )],
        'A deprecated save view of `typed-news/note` translates `"Old note"`; the saved HTML would hold the editor\'s language',
        '{tr("Old note")}',
    ),
    # Editor code may call tr in an initializer, but the value would land in the saved HTML.
    "static field": (
        [
            TR_IMPORT,
            ("final class NoteViews {\n", 'final class NoteViews {\n\tstatic final LABEL = tr("Static label");\n\n'),
            (SAVED_MESSAGE, '<p class="typed-note__message">{LABEL}</p>'),
        ],
        [],
        'The save view of `typed-news/note` reads `NoteViews.LABEL`, whose initializer translates `"Static label"`',
        'tr("Static label")',
    ),
}


def check_translated_saves(runtime: Runtime, project: Path) -> list[str]:
    """tr in a static block's save view, in a deprecated save, or in a static field a save view reads fails the build."""
    views = project / "src/typed/news/editor/NoteViews.hx"
    site = project / "src/typed/news/Site.hx"
    good_views, good_site = views.read_text(), site.read_text()
    codes = []
    for case, (view_edits, site_edits, message, marked) in TRANSLATED_SAVES.items():
        probe_views, probe_site = good_views, good_site
        for old, new in view_edits:
            assert probe_views.count(old) == 1, (case, old)
            probe_views = probe_views.replace(old, new, 1)
        for old, new in site_edits:
            assert probe_site.count(old) == 1, (case, old)
            probe_site = probe_site.replace(old, new, 1)
        line = next(number for number, text in enumerate(probe_views.splitlines(), start=1) if marked in text)
        views.write_text(probe_views)
        site.write_text(probe_site)
        before = output_snapshot(project)
        event = next(value for value in runtime.command(project, "build", expected=5) if value.get("event") == "diagnostic")
        failure = event["payload"]["diagnostic"]
        assert message in failure["message"], (case, failure)
        # The check's own code and fix (PluginErrors.TranslatedSaveView).
        assert failure["code"] == "WPHX7864", (case, failure)
        assert failure["remediations"] == [
            "Make the text the default of a block attribute, and print that attribute in the save view."
        ], (case, failure)
        assert f"src/typed/news/editor/NoteViews.hx:{line}:" in failure["message"], (case, failure)
        assert output_snapshot(project) == before, f"{case} changed the generated output"
        runtime.no_write += 1
        views.write_text(good_views)
        site.write_text(good_site)
        codes.append(failure["code"])
    return codes


def check_split_chunk(runtime: Runtime, project: Path, views: Path) -> str:
    """A bundle file the build does not publish fails the build instead of being dropped."""
    lazy = views.parent / "Lazy.hx"
    good = views.read_text()
    shutil.copyfile(FIXTURE / "split/Lazy.hx", lazy)
    # In a Void helper: inside the BrowserNode view, HXX would type the import's callback as markup.
    probe = good.replace(
        "\t\treturn <aside {...BlockProps.edit(",
        "\t\tloadLazy();\n\t\treturn <aside {...BlockProps.edit(",
        1,
    )
    probe = probe.rstrip().removesuffix("}") + (
        "\n\tstatic function loadLazy():Void {\n\t\tgenes.Genes.dynamicImport(Lazy -> Lazy.label());\n\t}\n}\n"
    )
    assert probe != good and "loadLazy();" in probe
    views.write_text(probe)
    before = output_snapshot(project)
    event = next(value for value in runtime.command(project, "build", expected=5) if value.get("event") == "diagnostic")
    failure = event["payload"]["diagnostic"]
    assert failure["code"] == "WPHX3505", failure
    assert event["stage"] == "asset-build", event
    assert output_snapshot(project) == before
    runtime.no_write += 1
    views.write_text(good)
    lazy.unlink()
    return failure["code"]


def expect_asset_refusal(runtime: Runtime, project: Path, views: Path, probe: str, message: str) -> str:
    """A bundle that the asset check refuses fails the build as WPHX3504 in asset-build and writes nothing."""
    good = views.read_text()
    views.write_text(probe)
    before = output_snapshot(project)
    event = next(value for value in runtime.command(project, "build", expected=5) if value.get("event") == "diagnostic")
    failure = event["payload"]["diagnostic"]
    assert failure["code"] == "WPHX3504" and event["stage"] == "asset-build", event
    assert message in failure["message"], failure
    assert output_snapshot(project) == before
    runtime.no_write += 1
    views.write_text(good)
    return failure["message"]


def check_refused_handles(runtime: Runtime, project: Path, views: Path) -> dict[str, str]:
    """A block view may not pull in wp-editor, which the widgets editor refuses, or a handle no catalog admits."""
    good = views.read_text()
    imports = "import wordpress.hx.gutenberg.browser.BrowserNode;\n"
    assert imports in good and "\t\t\t<PlainText\n" in good
    # A PluginSidebar in a block's edit view: its bundle would depend on wp-editor.
    sidebar = good.replace(
        imports,
        imports + "import wordpress.hx.gutenberg.editor.PluginSidebar;\nimport wordpress.hx.gutenberg.editor.SidebarName;\n",
        1,
    ).replace(
        "\t\t\t<PlainText\n",
        '\t\t\t<PluginSidebar name={SidebarName.literal("probe")} title="Probe"><span>Probe</span></PluginSidebar>\n\t\t\t<PlainText\n',
        1,
    )
    refused = {
        "wp-editor": expect_asset_refusal(
            runtime,
            project,
            views,
            sidebar,
            "the block editor script depends on script handle wp-editor, but block editor scripts also load in the widgets "
            "editor, where wp-editor is not allowed; move this to an editor entry",
        )
    }
    # @wordpress/notices, which @wordpress/scripts maps to wp-notices, a handle no catalog admits.
    store = views.parent / "NoticesStore.hx"
    shutil.copyfile(FIXTURE / "refused/NoticesStore.hx", store)
    notices = good.replace(
        "\t\treturn <aside {...BlockProps.edit(",
        "\t\tmentionNotices();\n\t\treturn <aside {...BlockProps.edit(",
        1,
    )
    notices = notices.rstrip().removesuffix("}") + (
        "\n\tstatic function mentionNotices():Void {\n\t\tjs.Browser.console.log(NoticesStore);\n\t}\n}\n"
    )
    refused["wp-notices"] = expect_asset_refusal(
        runtime,
        project,
        views,
        notices,
        "the editor bundle depends on script handle wp-notices, which the wp70-release browser catalogs do not admit",
    )
    store.unlink()
    return refused


def assert_package_holds(project: Path, slug: str, files: list[str]) -> int:
    """dist/<slug>.zip holds exactly these plugin files below one <slug>/ folder, with the published bytes."""
    plugin = project / "build/wordpress" / slug
    with zipfile.ZipFile(project / "dist" / f"{slug}.zip") as archive:
        names = archive.namelist()
        assert sorted(names) == sorted(f"{slug}/{path}" for path in files), names
        for path in files:
            assert archive.read(f"{slug}/{path}") == (plugin / path).read_bytes(), path
    return len(names)


def parse_asset(path: Path, handle: str) -> tuple[list[str], str]:
    """The dependencies and version of an editor.asset.php in the @wordpress/scripts format with the script handle added."""
    match = ASSET.match(path.read_text(encoding="utf-8"))
    assert match, f"editor.asset.php is not the @wordpress/scripts format with a handle: {path.read_text()!r}"
    assert match.group("handle") == handle, (match.group("handle"), handle)
    deps = match.group("deps")
    return ([] if deps == "" else [value[1:-1] for value in deps.split(", ")], match.group("version"))


def expect_typing_failure(runtime: Runtime, project: Path, entry: Path, good: str, case: str) -> None:
    (old, new), diagnostic, line = NEGATIVE_CASES[case]
    assert old in good, case
    entry.write_text(good.replace(old, new, 1))
    before = output_snapshot(project)
    documents = runtime.command(project, "build", expected=5)
    failure = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
    # A check with its own code (wordpresshx._internal.PluginErrors) starts its message with it; others fail as WPHX2002.
    coded = re.match(r"(WPHX7[0-9]{3}): ", diagnostic)
    assert failure["code"] == (coded.group(1) if coded else "WPHX2002"), (case, failure)
    message = failure["message"]
    assert diagnostic in message, (case, message)
    assert f"src/typed/news/Site.hx:{line}:" in message, (case, message)
    assert "/Users/" not in message and str(project) not in message, (case, message)
    entry.write_text(good)
    assert output_snapshot(project) == before, f"{case} changed the generated output"
    runtime.no_write += 1


def combined_site_source(source: str) -> str:
    """The static fixture's Site.hx with the scaffold lane's hooks, two REST routes and a settings page beside its block."""
    hooks = plugin_production.private_site_source("\tpublic static final definition = WordPress.plugin();\n}\n", "news")
    options, members = hooks.split("\t});\n", 1)
    options = options.removeprefix("\tpublic static final definition = WordPress.plugin({\n")
    result = source.replace(
        "WordPress.plugin({\n",
        "WordPress.plugin({\n"
        "\t\troutes: [\n"
        '\t\t\tRest.get("/greetings/{name:[a-z-]+}", Public, Greetings.greet),\n'
        '\t\t\tRest.get("/private-greetings/{name:[a-z-]+}", UserCan(ManageOptions), Greetings.greet)\n'
        "\t\t],\n"
        '\t\tsettings: [SettingsPage.of(NewsSettings, {title: "News settings", sanitize: {tagline: Greetings.tagline}})],\n'
        + options.replace("\t\t]\n", "\t\t],\n", 1),
        1,
    )
    result = result.replace("\t});\n}\n", "\t});" + members.removesuffix("}\n").rstrip("\n") + "\n}\n", 1)
    assert result != source and "countInit" in result and "Blocks.staticBlock" in result, result
    return result


def private_runtime(shared_runtime: Path, evidence: Path) -> Path:
    """A copy of the compiled CLI with the browser SDK exposed next to it.

    The SDK link points at this checkout, including .git and node_modules, so
    it must never sit in the shared runtime that other gates pack as the CLI
    package. Symbolic links such as php-quality stay links in the copy.
    """
    assert not (shared_runtime / "browser-sdk").exists(), "the shared CLI runtime must not expose the browser SDK"
    runtime_root = evidence / "runtime"
    shutil.copytree(shared_runtime, runtime_root, symlinks=True)
    subprocess.run(["bash", str(ROOT / "scripts/scaffold/expose-browser-sdk.sh"), str(runtime_root)], check=True)
    return runtime_root


def build_static(runtime: Runtime, evidence: Path, expected_dependencies: list[str]) -> dict[str, object]:
    """Check the static fixtures in order, keeping the first plugin for WordPress and the combined build."""
    expected_metadata = json.loads((FIXTURE / "expected/block.json").read_text())
    projects = []
    for name in ("first", "second"):
        parent = evidence / name
        parent.mkdir()
        runtime.scaffold(["new", "plugin", "typed-news", "--project", str(parent)])
        project = parent / "typed-news"
        entry = install_editor(project)
        projects.append((project, entry))
    (first, first_entry), (second, _) = projects

    first_build = runtime.command(first, "build")
    second_build = runtime.command(second, "build")
    for documents in (first_build, second_build):
        assert any(value.get("event") == "build-published" for value in documents)
        stages = {
            value["stage"]: value["status"]
            for value in documents
            if value.get("event") in ("stage-completed", "stage-skipped")
        }
        assert stages["browser-emission"] == "passed", stages
        assert stages["asset-build"] == "passed", stages
    assert output_snapshot(first) == output_snapshot(second), "two fresh builds differ"
    environment = check_environment(runtime.entry.parent, evidence, first)

    plugin = first / "build/wordpress/typed-news"
    plugin_files = [
        "typed-news.php",
        "includes/Bootstrap.php",
        "includes/PrivateBridge.php",
        "includes/autoload.php",
        "includes/register-adapters.php",
        "blocks/note/block.json",
        *EDITOR_FILES,
        "third-party-licenses.txt",
    ]
    assert sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()) == sorted(plugin_files)
    assert_public_plugin_permissions(plugin)
    assert_package_holds(first, "typed-news", plugin_files)

    metadata_bytes = (plugin / "blocks/note/block.json").read_bytes()
    assert json.loads(metadata_bytes) == expected_metadata, metadata_bytes
    assert metadata_bytes == (
        json.dumps(expected_metadata, sort_keys=True, separators=(",", ":")) + "\n"
    ).encode(), "block.json is not the canonical compact encoding"

    dependencies, version = parse_asset(plugin / "editor/editor.asset.php", "wphx-typed-news-editor")
    assert dependencies == expected_dependencies, dependencies
    assert parse_asset(second / "build/wordpress/typed-news/editor/editor.asset.php", "wphx-typed-news-editor") == (dependencies, version)
    script = (plugin / "editor/editor.js").read_text()
    assert "window.wp.blocks" in script and "window.wp.blockEditor" in script, "bundle did not use the WordPress globals"
    assert '"typed-news/note"' in script, "bundle does not register the block"
    assert "sourceMappingURL" not in script

    bridge = (plugin / "includes/PrivateBridge.php").read_text()
    assert "\t\t\\register_block_type( __DIR__ . '/../blocks/note' );\n" in bridge, bridge
    registrations = (plugin / "includes/register-adapters.php").read_text()
    assert "\\add_action( 'init', array( \\Typed\\News\\PrivateBridge::class, 'registerBlocks' ), 10, 0 );" in registrations

    emission = json.loads((first / "build/wordpress/.wphx/plugin-emission.json").read_text())
    assert emission["blocks"] == [{"directory": "blocks/note", "name": "typed-news/note"}]
    lanes = {entry["path"]: entry["lane"] for entry in emission["files"]}
    assert all(lanes[path] == "block-asset" for path in ("blocks/note/block.json", *EDITOR_FILES))
    quality = json.loads((first / "build/wordpress/.wphx/php-quality.json").read_text())
    assert quality["checks"]["publicPhpFileCount"] == 5 and quality["checks"]["privatePhpFileCount"] == 0

    before_replay = output_snapshot(first)
    replay = runtime.command(first, "build")
    ownership = next(
        value
        for value in replay
        if value.get("event") == "stage-completed" and value.get("stage") == "ownership-publish"
    )
    assert ownership["payload"]["reason"] == "no-op"
    assert output_snapshot(first) == before_replay

    good = first_entry.read_text()
    for case in NEGATIVE_CASES:
        expect_typing_failure(runtime, first, first_entry, good, case)

    translated_save = check_translated_saves(runtime, first)
    split_code = check_split_chunk(runtime, first, first / "src/typed/news/editor/NoteViews.hx")
    refused_handles = check_refused_handles(runtime, first, first / "src/typed/news/editor/NoteViews.hx")
    edge_plugin = check_edge_name(runtime, evidence)
    edge_version = parse_asset(edge_plugin / "editor/editor.asset.php", "wphx-typed-edge-editor")[1]
    return {
        "project": first,
        "plugin": plugin,
        "dependencies": dependencies,
        "version": version,
        "edgePlugin": edge_plugin,
        "edgeVersion": edge_version,
        "summary": {
            "freshTreeReplay": "byte-identical",
            "buildReplay": "no-op-byte-identical",
            "negativeCases": len(NEGATIVE_CASES) + 1,
            "environment": environment,
            "splitChunk": split_code,
            "translatedSave": translated_save,
            "refusedHandles": sorted(refused_handles),
            "edgeName": "typed-edge/my--note-",
        },
    }


def run(shared_runtime: Path) -> dict[str, object]:
    expected_asset = json.loads((FIXTURE / "expected/editor-asset.json").read_text())
    with tempfile.TemporaryDirectory(prefix="wordpresshx-plugin-blocks-") as raw:
        # npm resolves its working directory. Use the same physical path for
        # the local tarball so a symlinked TMPDIR stays out of the lockfile.
        evidence = Path(raw).resolve()
        runtime_root = private_runtime(shared_runtime, evidence)
        runtime = Runtime(runtime_root, exact_environment())
        # Only the compiled CLI and SDK are shared. The two suites write to
        # different project directories and count their own no-write checks.
        # Keep edits within each project serial and install both sets together.
        dynamic_runtime = Runtime(runtime_root, runtime.environment.copy())
        dynamic_blocks = import_module("test-plugin-dynamic-block")
        static, dynamic = run_checks([
            lambda: build_static(runtime, evidence, expected_asset["dependencies"]),
            lambda: dynamic_blocks.build(dynamic_runtime, evidence),
        ])
        first = static["project"]
        plugin = static["plugin"]
        dependencies = static["dependencies"]
        version = static["version"]

        wordpress = subprocess.run(
            [
                "bash",
                str(ROOT / "scripts/scaffold/test-plugin-blocks-wordpress.sh"),
                json.dumps(expected_asset["dependencies"]),
                str(plugin),
                "typed-news",
                "typed-news/note",
                version,
                str(static["edgePlugin"]),
                "typed-edge",
                "typed-edge/my--note-",
                static["edgeVersion"],
                "--dynamic",
                str(dynamic["plugin"]),
                str(dynamic["slug"]),
                str(dynamic["block"]),
                str(dynamic["version"]),
                json.dumps(dynamic["dependencies"]),
                json.dumps(dynamic["viewVersions"]),
            ],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
        )
        wordpress_summary = json.loads(wordpress.stdout.splitlines()[-1])
        assert wordpress_summary["outcome"] == "passed"

        # Hooks, REST routes (public and capability-checked), a block, and a
        # settings page share one adapter: the private runtime for the Haxe
        # callbacks, registerRestRoutes, can_manage_options, registerBlocks, and
        # the settings page methods, with no name collisions.
        site = first / "src/typed/news/Site.hx"
        site.write_text(combined_site_source(site.read_text()))
        (first / "src/typed/news/Greetings.hx").write_text(GREETINGS_SOURCE)
        (first / "src/typed/news/NewsSettings.hx").write_text(NEWS_SETTINGS_SOURCE)
        runtime.command(first, "build")
        bridge = (plugin / "includes/PrivateBridge.php").read_text()
        for required in (
            "\tpublic static function registerBlocks(): void {\n\t\t\\register_block_type( __DIR__ . '/../blocks/note' );\n",
            "\tpublic static function registerRestRoutes(): void {\n\t\t\\register_rest_route( 'typed-news/v1', '/greetings/(?P<name>[a-z-]+)', array(\n",
            "public static function filterTitle(",
            "public static function greet(",
            "public static function can_manage_options(",
            "\tpublic static function register_settings_pages(): void {\n"
            "\t\t\\add_options_page( \\__( 'News settings', 'typed-news' ), \\esc_html__( 'News settings', 'typed-news' ), 'manage_options', "
            "'typed-news', array( self::class, 'render_typed_news' ) );\n",
            "public static function register_settings(",
            "public static function register_settings_fields(",
            "public static function render_typed_news(",
            "public static function field_typed_news_tagline(",
            "public static function sanitize_typed_news_tagline(",
        ):
            assert required in bridge, (required, bridge)
        assert bridge.count("public static function registerBlocks(") == 1 and bridge.count("public static function registerRestRoutes(") == 1
        # One adapter method per name: PHP method names are case-insensitive.
        methods = re.findall(r"public static function ([A-Za-z0-9_]+)\(", bridge)
        assert len(methods) == len({name.lower() for name in methods}), methods
        registrations = (plugin / "includes/register-adapters.php").read_text()
        # Hand-written: the hook registrations, the three settings page
        # registrations, then one rest_api_init and one init registration.
        assert registrations == plugin_production.expected_registrations("Typed\\News") + (
            "\\add_action( 'admin_menu', array( \\Typed\\News\\PrivateBridge::class, 'register_settings_pages' ), 10, 0 );\n"
            "\\add_action( 'init', array( \\Typed\\News\\PrivateBridge::class, 'register_settings' ), 10, 0 );\n"
            "\\add_action( 'admin_init', array( \\Typed\\News\\PrivateBridge::class, 'register_settings_fields' ), 10, 0 );\n"
            "\\add_action( 'rest_api_init', array( \\Typed\\News\\PrivateBridge::class, 'registerRestRoutes' ), 10, 0 );\n"
            "\\add_action( 'init', array( \\Typed\\News\\PrivateBridge::class, 'registerBlocks' ), 10, 0 );\n"
        ), registrations
        emission = json.loads((first / "build/wordpress/.wphx/plugin-emission.json").read_text())
        assert emission["privateRuntime"] is not None
        assert emission["blocks"] == [{"directory": "blocks/note", "name": "typed-news/note"}]
        plan = json.loads((first / "build/wordpress/.wphx/plugin-plan.json").read_text())
        assert [route["path"] for route in plan["routes"]] == [
            "/greetings/(?P<name>[a-z-]+)",
            "/private-greetings/(?P<name>[a-z-]+)",
        ], plan["routes"]
        assert [page["slug"] for page in plan["settingsPages"]] == ["typed-news"], plan["settingsPages"]
        assert parse_asset(plugin / "editor/editor.asset.php", "wphx-typed-news-editor") == (dependencies, version)
        combined_files = sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file())
        for required in (
            "typed-news.php",
            "includes/PrivateBridge.php",
            "private/wordpresshx/classmap.php",
            "blocks/note/block.json",
            *EDITOR_FILES,
        ):
            assert required in combined_files, (required, combined_files)
        combined_package_files = assert_package_holds(first, "typed-news", combined_files)
        return {
            "schema": "wordpress-hx.plugin-blocks-summary.v1",
            **static["summary"],
            "hooksRoutesBlocksAndSettings": "one-adapter",
            "combinedPackageFiles": combined_package_files,
            "noWriteAssertions": runtime.no_write + dynamic_runtime.no_write,
            "editorDependencies": dependencies,
            "dynamicBlock": dynamic["summary"],
            "wordpress": wordpress_summary,
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-blocks.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
