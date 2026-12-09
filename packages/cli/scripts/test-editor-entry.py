#!/usr/bin/env python3
"""Compile the editor half of WordPress.plugin with Genes, as `wphx build` does.

The editor compile of a plugin types the packaged `wordpresshx.EditorEntry`
with the project's sources and the Gutenberg Genes profile
(packages/gutenberg/profiles/hxx-common.hxml): its `main` replays the browser
registration of every block that `WordPress.plugin` declares in the entry
point, and the markup package is stubs (`WordPress.stubPackage`). The
arguments below are the ones PluginEditorBuild.compile passes.

The fixture test/editor-entry is a plugin whose entry point imports editor
views and a markup function by name, and a server class of a sub-package
that reads WordPress through wordpresshx.api and has a PHP-only body. The
test checks, with expected values written by hand:

- the entry point compiles; the editor script's main registers the two
  blocks in declaration order and nothing else; neither the entry point, the
  server class, nor the markup class is emitted; each block's block.json
  names the plugin's editor script;
- an edit view outside the editor package, an edit view that is a markup
  function, an attributes class in the markup package, an edit view that
  calls a markup function, a block.json field the Gutenberg builder does
  not know, and a migration that reads a local of the code around
  `WordPress.plugin` fail with one positioned error each, in the file and
  line written below.

The compiles share one Haxe compile server, as `wphx dev` does.
"""

from __future__ import annotations

import json
import re
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
GUTENBERG = REPOSITORY / "packages/gutenberg"
FIXTURE = PACKAGE / "test/editor-entry"
SOURCE = FIXTURE / "src"
ERROR = re.compile(r"^(?P<path>[^:]+\.hx):(?P<line>\d+): (?:characters|lines) [0-9-]+ : (?P<message>.*)$")

SERVER_CODE = "which is server code that the editor compile does not type"

# entry point: (file below src, line, message)
NEGATIVE_CASES = {
    "shop.SiteEditOutside": (
        "shop/SiteEditOutside.hx",
        13,
        "edit must be a public static function of a class in the editor package shop.editor, the browser code that only "
        "the editor compile types",
    ),
    "shop.SiteEditMarkup": (
        "shop/SiteEditMarkup.hx",
        13,
        f"edit names shop.markup.BannerView, {SERVER_CODE}; a view is a public static function of a class in the editor "
        "package shop.editor",
    ),
    "shop.SiteAttributesMarkup": (
        "shop/SiteAttributesMarkup.hx",
        11,
        f"Blocks.staticBlock names shop.markup.Badge, {SERVER_CODE}, as its attributes class; the attributes are data "
        "that the editor and the server both read, so move the class next to the entry point class shop.SiteAttributesMarkup",
    ),
    # The call types against the stub's member, and the check after typing refuses it.
    "shop.SiteLeaky": (
        "shop/editor/Leaky.hx",
        11,
        f"shop.editor.Leaky uses shop.markup.BannerView, {SERVER_CODE}; if both sides need it, move it next to the entry "
        "point class shop.SiteLeaky",
    ),
    "shop.SiteUnknownField": ("shop/SiteUnknownField.hx", 14, "WPX6110: unknown field viewScript."),
    # The editor entry's main replays the registration, where the local does not exist.
    "shop.SiteCapturedLocal": (
        "shop/SiteCapturedLocal.hx",
        22,
        "The block shop/note uses the local variable keep of the code around WordPress.plugin; the editor script "
        "registers the block from its own entry, where that variable does not exist, so use a static field or a "
        "literal instead",
    ),
}


def lix_haxe() -> str:
    """The Haxe shim next to `lix`, which resolves packages/gutenberg's scoped libraries."""
    lix = subprocess.run(["bash", "-c", "command -v lix"], text=True, capture_output=True, check=True).stdout.strip()
    shim = Path(lix).parent / "haxe"
    if not shim.exists():
        raise SystemExit("the editor entry test needs the Lix Haxe shim next to lix")
    return str(shim)


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def arguments(entry_point: str, api: Path, output: Path) -> list[str]:
    """PluginEditorBuild.compile's arguments for the fixture, with this compile's private output directory."""
    return [
        "profiles/hxx-common.hxml",
        "-cp",
        "../build/src",
        "-D",
        "wordpress_hx_browser_hxx_catalog=data-store,editor-plugin,static-block",
        "-cp",
        str(api),
        "-cp",
        str(SOURCE),
        "-main",
        "wordpresshx.EditorEntry",
        "-D",
        "wordpress-hx-editor",
        "-D",
        "wordpress-hx-project-id=shop",
        "-D",
        f"wordpress-hx-entry-point={entry_point}",
        "-D",
        f"wordpress-hx-source-roots={SOURCE}",
        "--macro",
        "wordpresshx.WordPress.stubPackage('shop.markup')",
        "-D",
        "wordpress_hx_block_editor_script=editor/editor.js",
        "-D",
        f"wordpress_hx_static_block_plan={output / 'static-block-plan.json'}",
        "-D",
        f"wordpress_hx_static_block_output={output / 'metadata'}",
        "-js",
        str(output / "tsx/editor.tsx"),
    ]


def compile_entry(haxe: str, port: int, entry_point: str, api: Path, output: Path) -> subprocess.CompletedProcess[str]:
    (output / "tsx").mkdir(parents=True)
    (output / "metadata").mkdir()
    return subprocess.run(
        [haxe, "--connect", str(port), *arguments(entry_point, api, output)],
        cwd=GUTENBERG,
        text=True,
        capture_output=True,
        check=False,
    )


def check_positive(haxe: str, port: int, api: Path, scratch: Path) -> dict[str, object]:
    output = scratch / "positive"
    result = compile_entry(haxe, port, "shop.Site", api, output)
    if result.returncode != 0:
        raise SystemExit(f"the fixture's editor compile failed:\n{result.stderr}")
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    registrations = re.findall(r'registerBlockType\("([a-z0-9/-]+)"', main)
    if registrations != ["shop/banner", "shop/note"]:
        raise SystemExit(f"the editor script registers {registrations}, expected shop/banner then shop/note:\n{main}")
    emitted = sorted(path.relative_to(output / "tsx").as_posix() for path in (output / "tsx").rglob("*.tsx"))
    for absent in ("shop/Site.tsx", "shop/server/Orders.tsx", "shop/markup/BannerView.tsx", "wordpresshx/WordPress.tsx"):
        if absent in emitted:
            raise SystemExit(f"the editor compile emitted {absent}: {emitted}")
    for present in ("shop/editor/BannerEditor.tsx", "shop/editor/NoteViews.tsx"):
        if present not in emitted:
            raise SystemExit(f"the editor compile did not emit {present}: {emitted}")
    for directory in ("banner", "note"):
        metadata = json.loads((output / "metadata/blocks" / directory / "block.json").read_text(encoding="utf-8"))
        if metadata["name"] != f"shop/{directory}" or metadata["editorScript"] != "file:../../editor/editor.js":
            raise SystemExit(f"block.json of shop/{directory} is not the expected one: {metadata}")
    plan = json.loads((output / "static-block-plan.json").read_text(encoding="utf-8"))
    kinds = [(block["name"], block["kind"], block["attributesClass"]) for block in plan["blocks"]]
    if kinds != [("shop/banner", "dynamic", "shop.Banner"), ("shop/note", "static", "shop.editor.Note")]:
        raise SystemExit(f"the editor compile's block plan differs: {kinds}")
    return {"registrations": registrations, "emittedModules": len(emitted)}


def check_negative(haxe: str, port: int, api: Path, scratch: Path, entry_point: str) -> None:
    path, line, message = NEGATIVE_CASES[entry_point]
    result = compile_entry(haxe, port, entry_point, api, scratch / entry_point)
    lines = [line for line in result.stderr.splitlines() if " : Warning : " not in line]
    errors = [match for match in map(ERROR.match, lines) if match is not None]
    if result.returncode == 0 or not errors:
        raise SystemExit(f"{entry_point}: a positioned error was expected:\n{result.stderr}")
    first = errors[0]
    if (first["path"], int(first["line"]), first["message"]) != (str(SOURCE / path), line, message):
        raise SystemExit(
            f"{entry_point}: unexpected error:\n  actual:   {first.group(0)}\n  expected: {SOURCE / path}:{line}: {message}"
        )


def main() -> None:
    haxe = lix_haxe()
    port = free_port()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-editor-entry-") as raw:
        # Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
        scratch = Path(raw).resolve()
        api = scratch / "api"
        # The project API and the editor entry, where wphx materializes them for the editor compile.
        subprocess.run(["cp", "-R", str(PACKAGE / "project-api"), str(api)], check=True)
        server = subprocess.Popen([haxe, "--wait", str(port)], cwd=GUTENBERG, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for _ in range(100):
                if subprocess.run([haxe, "--connect", str(port), "-version"], cwd=GUTENBERG, capture_output=True).returncode == 0:
                    break
                time.sleep(0.1)
            started = time.monotonic()
            positive = check_positive(haxe, port, api, scratch)
            for entry_point in NEGATIVE_CASES:
                check_negative(haxe, port, api, scratch, entry_point)
            seconds = round(time.monotonic() - started, 1)
        finally:
            server.terminate()
            server.wait(timeout=30)
    print(
        json.dumps(
            {
                "check": "wordpresshx-editor-entry-v1",
                "positive": positive,
                "negativeCases": len(NEGATIVE_CASES),
                "seconds": seconds,
                "outcome": "passed",
            },
            sort_keys=True,
        )
    )


if __name__ == "__main__":
    main()
    sys.exit(0)
