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

- the entry point compiles for each of the plugin's two scripts: the block
  script's main registers the two blocks in declaration order and nothing
  else, and emits no editor entry module; the editor extensions script's
  compile (-D wordpress-hx-editor-extensions) runs the three editor entries
  in declaration order (the store, the onLoad call, the sidebar with its
  derived name, its title translated with the slug as the text domain, and
  its post types) and nothing else, writes the same entries to its editor
  plan, and emits no block view; the sidebar view's tr and trn calls carry
  the translators: comments of PANEL_COMMENTED_CALLS, each just before its
  gettext call, and the text without values or comment has none;
  neither the entry point, the server class, nor the markup class is emitted;
  each block's block.json names the plugin's editor script;
- an edit view outside the editor package, an edit view that is a markup
  function, an attributes class in the markup package, an edit view that
  calls a markup function, a block.json field the Gutenberg builder does
  not know, and a migration that reads a local of the code around
  `WordPress.plugin` fail with one positioned error each, in the file and
  line written below; so do a sidebar view that takes an argument, a sidebar
  view that is a markup function, a sidebar view outside the editor package,
  an onLoad function that takes an argument, a private onLoad function, and
  a store entry that names an Int.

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

# entry point: (file below src, line, message)
NEGATIVE_CASES = {
    "shop.SiteEditOutside": (
        "shop/SiteEditOutside.hx",
        13,
        "WPHX7602: `shop/banner` edit view `shop.server.Orders.count` is outside the editor package `shop.editor`, whose "
        "code runs in the browser. Fix: Move `shop.server.Orders.count` into `shop.editor`.",
    ),
    "shop.SiteEditMarkup": (
        "shop/SiteEditMarkup.hx",
        13,
        "WPHX7602: `shop/banner` edit view `shop.markup.BannerView.render` is in the markup package `shop.markup`, whose "
        "code runs only on the server. Fix: Move `shop.markup.BannerView.render` into `shop.editor`.",
    ),
    "shop.SiteAttributesMarkup": (
        "shop/SiteAttributesMarkup.hx",
        11,
        "WPHX7020: Attributes class `shop.markup.Badge` of `Blocks.staticBlock` is in the markup package `shop.markup`, "
        "which the browser code cannot use. Fix: Move `shop.markup.Badge` out of `shop.markup`.",
    ),
    # The call types against the stub's member, and the check after typing refuses it.
    "shop.SiteLeaky": (
        "shop/editor/Leaky.hx",
        11,
        "WPHX7601: `shop.editor.Leaky` uses `shop.markup.BannerView` of the markup package `shop.markup`, whose code runs "
        "only on the server. Fix: Move `shop.markup.BannerView` out of `shop.markup`, next to the entry point class.",
    ),
    "shop.SiteUnknownField": ("shop/SiteUnknownField.hx", 14, "WPX6110: unknown field viewScript."),
    # Editor entries: the replay types each against the Gutenberg SDK, at the member it names.
    "shop.SiteSidebarViewType": (
        "shop/SiteSidebarViewType.hx",
        11,
        "(label : String) -> wordpress.hx.gutenberg.react.ReactNode should be () -> wordpress.hx.gutenberg.react.ReactNode",
    ),
    "shop.SiteSidebarMarkup": (
        "shop/SiteSidebarMarkup.hx",
        11,
        "WPHX7602: `Editor.sidebar` view `shop.markup.BannerView.render` is in the markup package `shop.markup`, whose "
        "code runs only on the server. Fix: Move `shop.markup.BannerView.render` into `shop.editor`.",
    ),
    "shop.SiteSidebarOutside": (
        "shop/SiteSidebarOutside.hx",
        11,
        "WPHX7602: `Editor.sidebar` view `shop.Helpers.view` is outside the editor package `shop.editor`, whose code runs "
        "in the browser. Fix: Move `shop.Helpers.view` into `shop.editor`.",
    ),
    "shop.SiteOnLoadArgument": ("shop/SiteOnLoadArgument.hx", 11, "(label : String) -> Void should be () -> Void"),
    "shop.SiteOnLoadPrivate": ("shop/SiteOnLoadPrivate.hx", 11, "Cannot access private field hidden"),
    "shop.SiteStoreType": (
        "shop/SiteStoreType.hx",
        11,
        "Int should be wordpress.hx.gutenberg.data.TypedDataStore<Unknown<0>, Unknown<1>>",
    ),
    # The editor entry's main replays the registration, where the local does not exist.
    "shop.SiteCapturedLocal": (
        "shop/SiteCapturedLocal.hx",
        22,
        "WPHX7409: Block `shop/note` reads the local variable `keep` of the code around `WordPress.plugin`, which the "
        "browser script that registers the block does not have. Fix: Replace `keep` with a static field or a literal.",
    ),
}

EXTENSIONS_CASES = {
    "shop.SiteSidebarViewType",
    "shop.SiteSidebarMarkup",
    "shop.SiteSidebarOutside",
    "shop.SiteOnLoadArgument",
    "shop.SiteOnLoadPrivate",
    "shop.SiteStoreType",
}


# Hand-written from shop/editor/Panel.hx and the rule of wordpresshx.I18n: the `comment` option, or each
# placeholder with the name of its value, printed by Genes as a block comment just before the
# gettext call (inside sprintf for a text with values). tr("Shop panel") has no values and no comment.
PANEL_COMMENTED_CALLS = (
    '/* translators: %1$s: shop */ __("%1$s (shop)", "shop")',
    '/* translators: %1$d: count */ _n("%1$d item left", "%1$d items left", count, "shop")',
    '/* translators: a button that opens the shop */ _x("Open", "verb", "shop")',
    '/* translators: 1: shop, 2: count */ __("%1$s has %2$d items", "shop")',
    '/* translators: the name of the shop */ __("%1$s is open", "shop")',
)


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


def catalogs() -> str:
    """Every wp70-release browser HXX catalog of the SDK, in name order, as wphx selects them."""
    names = sorted(path.name for path in (GUTENBERG / "src/wordpress/hx/gutenberg/profile").glob("wp70-release.*.browser-hxx.json"))
    return ",".join(name.removeprefix("wp70-release.").removesuffix(".browser-hxx.json") for name in names)


def arguments(entry_point: str, api: Path, output: Path, extensions: bool) -> list[str]:
    """PluginEditorBuild.compile's arguments for one of the fixture's scripts, with this compile's private output directory."""
    part = (
        ["-D", "wordpress-hx-editor-extensions", "-D", f"wordpress-hx-editor-plan={output / 'editor-plan.txt'}"]
        if extensions
        else [
            "-D",
            "wordpress_hx_block_editor_script=editor/editor.js",
            "-D",
            f"wordpress_hx_static_block_plan={output / 'static-block-plan.json'}",
            "-D",
            f"wordpress_hx_static_block_output={output / 'metadata'}",
        ]
    )
    return [
        "profiles/hxx-common.hxml",
        "-cp",
        "../build/src",
        "-D",
        f"wordpress_hx_browser_hxx_catalog={catalogs()}",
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
        "--macro",
        "wordpresshx.WordPress.retypeProjectSources()",
        *part,
        "-js",
        str(output / ("tsx/extensions.tsx" if extensions else "tsx/editor.tsx")),
    ]


def compile_entry(
    haxe: str, port: int, entry_point: str, api: Path, output: Path, extensions: bool = False
) -> subprocess.CompletedProcess[str]:
    (output / "tsx").mkdir(parents=True)
    (output / "metadata").mkdir()
    return subprocess.run(
        [haxe, "--connect", str(port), *arguments(entry_point, api, output, extensions)],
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
    # Hand-written from Site.hx: the block script registers only the blocks, in declaration order.
    statements = [line.strip() for line in main.splitlines()[1:] if line.strip() not in ("", "}")]
    expected_statements = [
        'registerBlockType("shop/banner", {"edit": BannerEditor.edit});',
        'registerBlockType("shop/note", {"edit": NoteViews.edit, "save": NoteViews.save, "deprecated": []});',
    ]
    if statements != expected_statements:
        raise SystemExit(f"the block script's main differs:\n" + "\n".join(statements))
    if (output / "editor-plan.txt").exists():
        raise SystemExit("the block script's compile wrote an editor plan")
    emitted = sorted(path.relative_to(output / "tsx").as_posix() for path in (output / "tsx").rglob("*.tsx"))
    for absent in ("shop/Site.tsx", "shop/server/Orders.tsx", "shop/markup/BannerView.tsx", "wordpresshx/WordPress.tsx"):
        if absent in emitted:
            raise SystemExit(f"the editor compile emitted {absent}: {emitted}")
    for absent in ("shop/editor/Counter.tsx", "shop/editor/Panel.tsx"):
        if absent in emitted:
            raise SystemExit(f"the block script's compile emitted the editor entry module {absent}: {emitted}")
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
    return {"registrations": registrations, "emittedModules": len(emitted), "extensions": check_extensions(haxe, port, api, scratch)}


def check_extensions(haxe: str, port: int, api: Path, scratch: Path) -> int:
    """The editor extensions script's compile of the same Site.hx runs only the editor entries."""
    output = scratch / "positive-extensions"
    result = compile_entry(haxe, port, "shop.Site", api, output, extensions=True)
    if result.returncode != 0:
        raise SystemExit(f"the fixture's editor extensions compile failed:\n{result.stderr}")
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    # Hand-written from Site.hx: the editor entries in declaration order. The sidebar is named after the
    # slug and its view's class, and its title is translated with the slug as the text domain.
    statements = [line.strip() for line in main.splitlines()[1:] if line.strip() not in ("", "}")]
    expected_statements = [
        "register(Counter.store);",
        "Counter.watch();",
        'EditorSidebar.register(PluginName.parse("shop-panel"), __("Shop panel", "shop"), '
        '[PostTypeName.parse("post"), PostTypeName.parse("product")], Panel.render);',
    ]
    if statements != expected_statements:
        raise SystemExit(f"the editor extensions script's main differs:\n" + "\n".join(statements))
    editor_plan = (output / "editor-plan.txt").read_text(encoding="utf-8")
    if editor_plan != "store shop.editor.Counter.store\nonLoad shop.editor.Counter.watch\nsidebar shop-panel\n":
        raise SystemExit(f"the editor extensions compile's editor plan differs: {editor_plan!r}")
    emitted = sorted(path.relative_to(output / "tsx").as_posix() for path in (output / "tsx").rglob("*.tsx"))
    # Neither the block views nor the block builder reach the extensions script.
    for absent in ("shop/editor/BannerEditor.tsx", "shop/editor/NoteViews.tsx", "shop/Site.tsx"):
        if absent in emitted:
            raise SystemExit(f"the editor extensions compile emitted {absent}: {emitted}")
    if (output / "static-block-plan.json").exists():
        raise SystemExit("the editor extensions compile wrote a block plan")
    panel = (output / "tsx/shop/editor/Panel.tsx").read_text(encoding="utf-8")
    for call in PANEL_COMMENTED_CALLS:
        if panel.count(call) != 1:
            raise SystemExit(f"Panel.tsx does not hold `{call}` once:\n{panel}")
    if panel.count("/* translators:") != len(PANEL_COMMENTED_CALLS) or '*/ __("Shop panel"' in panel or '__("Shop panel", "shop")' not in panel:
        raise SystemExit(f"Panel.tsx has other translators: comments than PANEL_COMMENTED_CALLS:\n{panel}")
    return len(expected_statements)


def check_negative(haxe: str, port: int, api: Path, scratch: Path, entry_point: str) -> None:
    path, line, message = NEGATIVE_CASES[entry_point]
    # Editor entries are typed by the editor extensions script's compile.
    extensions = entry_point in EXTENSIONS_CASES
    result = compile_entry(haxe, port, entry_point, api, scratch / entry_point, extensions)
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
