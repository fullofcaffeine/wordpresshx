#!/usr/bin/env python3
"""Build a scaffolded plugin with one Haxe static block through `wphx build`.

The project declares the block once, in `<package>.editor.Editor`, with
`StaticBlock.register`. One `wphx build` must type it with Genes, write
`block.json`, bundle `editor.js` with `@wordpress/scripts`, and register the
block from the plugin's generated PHP. The test checks:

- two fresh projects build byte-identical plugin trees and ZIPs, and a replay
  is an ownership no-op;
- `block.json` equals the hand-written golden in
  packages/cli/test/plugin-blocks/expected/block.json;
- `editor.asset.php` has the exact dependency handles in
  packages/cli/test/plugin-blocks/expected/editor-asset.json and a content
  version;
- statically wrong block declarations fail during Haxe typing at the authored
  position and change no output;
- WordPress 7.0 registers the block with the bundle's script, and the editor
  and public page show the saved markup (test-plugin-blocks-wordpress.sh).
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from importlib import import_module  # noqa: E402

plugin_production = import_module("test-plugin-production")
Runtime = plugin_production.Runtime
exact_environment = plugin_production.exact_environment
output_snapshot = plugin_production.output_snapshot
assert_public_plugin_permissions = plugin_production.assert_public_plugin_permissions

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-blocks"
ASSET = re.compile(
    r"^<\?php return array\('dependencies' => array\((?P<deps>(?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), "
    r"'version' => '(?P<version>[0-9a-f]{20})'\);\n$"
)
BLOCK_FILES = ("block.json", "editor.asset.php", "editor.js")

# case: (edit applied to Editor.hx, compiler diagnostic, source line of the error)
NEGATIVE_CASES: dict[str, tuple[tuple[str, str], str, int]] = {
    "missing title": (
        ('\t\t\ttitle: "Typed note",\n', ""),
        "WPX6110: missing required field title.",
        9,
    ),
    "untyped category": (
        ("category: BlockCategory.Text,", 'category: "text",'),
        "WPX6027: block category must use wordpress.hx.gutenberg.block.BlockCategory",
        12,
    ),
    "unknown metadata": (
        ('\t\t\ticon: "edit",\n', '\t\t\ticon: "edit",\n\t\t\teditorScript: "file:./other.js",\n'),
        "WPX6110: unknown field editorScript.",
        15,
    ),
    "save view as edit": (
        ("edit: Note.edit,", "edit: Note.save,"),
        "WPX6112: edit must accept wordpress.hx.gutenberg.block.EditProps<typed.news.editor.NoteAttributes.NoteAttributes>.",
        20,
    ),
}


def install_editor(project: Path) -> Path:
    editor = project / "src/typed/news/editor"
    editor.mkdir(parents=True)
    for source in sorted((FIXTURE / "editor").glob("*.hx")):
        shutil.copyfile(source, editor / source.name)
    return editor / "Editor.hx"


def parse_asset(path: Path) -> tuple[list[str], str]:
    match = ASSET.match(path.read_text(encoding="utf-8"))
    assert match, f"editor.asset.php is not the @wordpress/scripts format: {path.read_text()!r}"
    deps = match.group("deps")
    return ([] if deps == "" else [value[1:-1] for value in deps.split(", ")], match.group("version"))


def expect_typing_failure(runtime: Runtime, project: Path, entry: Path, good: str, case: str) -> None:
    (old, new), diagnostic, line = NEGATIVE_CASES[case]
    assert old in good, case
    entry.write_text(good.replace(old, new, 1))
    before = output_snapshot(project)
    documents = runtime.command(project, "build", expected=6)
    failure = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
    assert failure["code"] == "WPHX2002", (case, failure)
    message = failure["message"]
    assert diagnostic in message, (case, message)
    assert f"src/typed/news/editor/Editor.hx:{line}:" in message, (case, message)
    assert "/Users/" not in message and str(project) not in message, (case, message)
    entry.write_text(good)
    assert output_snapshot(project) == before, f"{case} changed the generated output"
    runtime.no_write += 1


def run(runtime_root: Path) -> dict[str, object]:
    expected_metadata = json.loads((FIXTURE / "expected/block.json").read_text())
    expected_asset = json.loads((FIXTURE / "expected/editor-asset.json").read_text())
    with tempfile.TemporaryDirectory(prefix="wordpresshx-plugin-blocks-") as raw:
        evidence = Path(raw)
        runtime = Runtime(runtime_root, exact_environment())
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

        plugin = first / "build/wordpress/typed-news"
        assert sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()) == sorted(
            [
                "typed-news.php",
                "includes/Bootstrap.php",
                "includes/PrivateBridge.php",
                "includes/autoload.php",
                "includes/register-adapters.php",
                *[f"blocks/note/{name}" for name in BLOCK_FILES],
            ]
        )
        assert_public_plugin_permissions(plugin)

        metadata_bytes = (plugin / "blocks/note/block.json").read_bytes()
        assert json.loads(metadata_bytes) == expected_metadata, metadata_bytes
        assert metadata_bytes == (
            json.dumps(expected_metadata, sort_keys=True, separators=(",", ":")) + "\n"
        ).encode(), "block.json is not the canonical compact encoding"

        dependencies, version = parse_asset(plugin / "blocks/note/editor.asset.php")
        assert dependencies == expected_asset["dependencies"], dependencies
        assert parse_asset(second / "build/wordpress/typed-news/blocks/note/editor.asset.php") == (dependencies, version)
        script = (plugin / "blocks/note/editor.js").read_text()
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
        assert all(lanes[f"blocks/note/{name}"] == "block-asset" for name in BLOCK_FILES)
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

        second_block = good.replace(
            "\t}\n}\n",
            '\t\tStaticBlock.register(NoteAttributes, {\n\t\t\tname: "typed-news/second",\n\t\t\ttitle: "Second",\n'
            "\t\t\tcategory: BlockCategory.Text,\n\t\t\tedit: Note.edit,\n\t\t\tsave: Note.save\n\t\t});\n\t}\n}\n",
        )
        first_entry.write_text(second_block)
        before = output_snapshot(first)
        documents = runtime.command(first, "build", expected=6)
        failure = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
        assert failure["code"] == "WPHX3502", failure
        assert output_snapshot(first) == before
        runtime.no_write += 1
        first_entry.write_text(good)

        wordpress = subprocess.run(
            [
                "bash",
                str(ROOT / "scripts/scaffold/test-plugin-blocks-wordpress.sh"),
                str(plugin),
                "typed-news",
                "typed-news/note",
                json.dumps(expected_asset["dependencies"]),
                version,
            ],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
        )
        wordpress_summary = json.loads(wordpress.stdout.splitlines()[-1])
        assert wordpress_summary["outcome"] == "passed"

        # Hooks and blocks share one adapter: the hook callbacks' private runtime and registerBlocks.
        site = first / "src/typed/news/Site.hx"
        site.write_text(plugin_production.private_site_source(site.read_text(), "news"))
        runtime.command(first, "build")
        bridge = (plugin / "includes/PrivateBridge.php").read_text()
        assert "\t\t\\register_block_type( __DIR__ . '/../blocks/note' );\n" in bridge, bridge
        assert "public static function filterTitle(" in bridge, bridge
        registrations = (plugin / "includes/register-adapters.php").read_text()
        assert registrations == plugin_production.expected_registrations("Typed\\News") + (
            "\\add_action( 'init', array( \\Typed\\News\\PrivateBridge::class, 'registerBlocks' ), 10, 0 );\n"
        ), registrations
        emission = json.loads((first / "build/wordpress/.wphx/plugin-emission.json").read_text())
        assert emission["privateRuntime"] is not None
        assert emission["blocks"] == [{"directory": "blocks/note", "name": "typed-news/note"}]
        assert parse_asset(plugin / "blocks/note/editor.asset.php") == (dependencies, version)
        return {
            "schema": "wordpress-hx.plugin-blocks-summary.v1",
            "freshTreeReplay": "byte-identical",
            "buildReplay": "no-op-byte-identical",
            "negativeCases": len(NEGATIVE_CASES) + 1,
            "hooksAndBlocks": "one-adapter",
            "noWriteAssertions": runtime.no_write,
            "editorDependencies": dependencies,
            "wordpress": wordpress_summary,
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-blocks.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
