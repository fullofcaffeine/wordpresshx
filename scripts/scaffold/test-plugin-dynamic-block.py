#!/usr/bin/env python3
"""Build a scaffolded plugin with two Haxe blocks through `wphx build`.

The project declares both blocks in `typed.cards.Site`, in
`WordPress.plugin({blocks: [...]})`: the dynamic block typed-cards/card,
whose render function `typed.cards.markup.CardView.render` takes the
attributes as one `Card`, and the static block typed-cards/note, whose views
are the static block lane's (test-plugin-blocks.py), and two editor
entries in `editor: [...]`: an `Editor.onLoad` function and an
`Editor.sidebar`. One `wphx build` must type the plan, type the editor views
and the editor entries with Genes from the packaged editor entry, in one
compile each, compile the markup package through reflaxe.php, write each
block's `block.json`, bundle the block script and the editor extensions
script, register both blocks from the plugin's generated PHP, the card with
a render adapter as its `render_callback`, and enqueue the editor extensions
script on `enqueue_block_editor_assets` except in the widgets editors. The
test checks:

- the plugin file inventory, that `dist/typed-cards.zip` holds exactly
  those files with the published bytes, both `block.json` files against the
  hand-written goldens in packages/cli/test/plugin-dynamic-block/expected
  (the card's with its `usesContext`, `style` and `viewScript`, the note's
  with none of them), the shared `editor/editor.asset.php` (its
  dependencies and its handle wphx-typed-cards-editor), that the editor
  script registers both blocks, and that no server code reached it;
- the card's stylesheet, published as `blocks/card/style.css` with the
  bytes of the project's `assets/card.css`, and the view script
  `view/view.js` with its `view/view.asset.php` (no dependencies, the handle
  wphx-typed-cards-view), which runs the card's `viewScript` function and
  holds no editor code, while the editor script does not hold that function;
- a second view in the final ZIP, with one entry per block and a shared
  translated message. The runtime plus card entry must be smaller than
  loading both callbacks in the single script;
- the render adapter, which passes the checked attributes as one record,
  and the method that enqueues the editor extensions script, the hook
  registrations, the loader, and the markup class against the goldens
  reviewed by hand in packages/cli/test/plugin-dynamic-block/expected;
- a render function that does not return ServerMarkup, one that takes an
  attribute instead of the record, one that leaves out the context record,
  one that takes the inner content before the context, one renamed with
  @:native, one in the editor package, a hook callback named like the
  render adapter, an edit view in the markup package, a stylesheet outside
  the asset roots or missing, and a view script function in the markup
  package fail during Haxe typing at the authored position in Site.hx and
  change no output;
- a view script function that uses a block editor package (PlainText of
  @wordpress/block-editor), which would bring it to public pages, fails the
  build as WPHX3504 and changes no output;
- markup that reads a context value that the context class does not
  declare, and so `usesContext` does not list, fails at that read in the
  markup package's compile and changes no output;
- a plan rewritten by a project macro so that a context value has another
  type fails in the markup package's compile (WPHX7005) at the context
  class and changes no output;
- a stylesheet that is a symbolic link fails with the project's inputs
  (WPHX1008), one that is not UTF-8 fails the build (WPHX3508), and a plan
  rewritten to point the stylesheet outside the asset roots, to drop the
  stylesheet that block.json names, or to name another view script
  function fails a plan check (WPHX3301); none changes the output;
- the card's edit view shows CountStars.tsx, a React component in
  TypeScript, whose React is WordPress's own script `react`; a prop that
  the extern lacks, an extern and a component that disagree, imports in the
  component that wphx does not bundle, and `@:jsRequire` paths that name no
  file of the project each fail at the authored line and change no output;
- the card's edit view also shows a component of an npm package, which the
  test writes and installs: it is in the editor script, and its license is in
  `third-party-licenses.txt` (test-npm-packages.py has the mistakes);
- `wphx dev` accepts every published file, the stylesheet, the view script
  and the licenses too, and goes on to start WordPress;
- a server class that Site.hx imports for a hook, with an unguarded
  `Sys.time()`, fails the editor compile with an error at its import in
  Site.hx before Haxe's own error, and changes no output;
- an import of a missing type that only the server compiles would read, in
  the editor package's import.hx, and one that only the editor compile would
  read, in the markup package's, pass `wphx check`; swapped, each fails at
  its import.hx (no lane reads the other lane's import.hx).

`test-plugin-blocks.py` calls `build` and installs the plugin in the same
WordPress 7.0 site as the static block plugins
(test-plugin-blocks-wordpress.sh --dynamic), where both blocks register,
share one block script, and are inserted, saved and rendered, the editor
extensions script loads once in the post editor and not in Appearance >
Widgets, and no request calls _doing_it_wrong().
"""

from __future__ import annotations

import json
import shutil
import subprocess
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
NOTE_FIXTURE = ROOT / "packages/cli/test/plugin-blocks/editor"
SLUG = "typed-cards"
BLOCK = "typed-cards/card"
NOTE_BLOCK = "typed-cards/note"
CARD_VIEW_PATH = "includes/markup/modules/5_typed/5_cards/6_markup/8_CardView/8_CardView.php"

RENDER_FROM = "\tpublic static function render(card:Card, context:CardContext, content:BlockContent):ServerMarkup {\n"
RENDER_LINE = "\t\t\t\trender: CardView.render\n"
EDIT_LINE = "\t\t\t\tedit: CardEditor.edit,\n"
STYLE_LINE = '\t\t\t\tstyle: "assets/card.css",\n'
VIEW_LINE = "\t\t\t\tviewScript: CardFront.start,\n"

# case: (file below src/typed/cards, (old, new) edit, diagnostic); every error is at the
# render or edit line of Site.hx, which the macro checks in the server or the editor compile.
NEGATIVE_CASES: dict[str, tuple[str, tuple[str, str], str, str]] = {
    # The adapter returns the render function's result to WordPress unchanged,
    # so a render function that returns a plain String could return raw input.
    "render returns String": (
        "markup/CardView.hx",
        (
            RENDER_FROM,
            "\tpublic static function render(card:Card, context:CardContext, content:BlockContent):String {\n\t\treturn card.title;\n\t}\n\n"
            + RENDER_FROM.replace("function render(", "function markup("),
        ),
        "WPHX7059: `typed-cards/card` render function `typed.cards.markup.CardView.render` returns `String`, but "
        "WordPress prints what a render function returns as HTML as it is. Fix: Change the return type of "
        "`typed.cards.markup.CardView.render` to `ServerMarkup`.",
        "render: CardView.render",
    ),
    # One parameter per attribute is the old form: render takes the record.
    "render takes an attribute instead of the record": (
        "markup/CardView.hx",
        (RENDER_FROM, RENDER_FROM.replace("card:Card", "title:String")),
        # A report quotes at most 60 characters of what the author wrote.
        "WPHX7408: `typed-cards/card` render function `typed.cards.markup.CardView.render` takes "
        "`(title:String, context:typed.cards.CardContext, content:Bloc...`, not "
        "the block's attributes class `Card` first. Fix: Change the parameters of `typed.cards.markup.CardView.render` "
        "to start with `card:Card, context:CardContext`.",
        "render: CardView.render",
    ),
    # The block declares its context, so render takes the context record right after the attributes.
    "render leaves out the context": (
        "markup/CardView.hx",
        (RENDER_FROM, RENDER_FROM.replace("card:Card, context:CardContext, content:BlockContent", "card:Card")),
        "WPHX7408: `typed-cards/card` render function `typed.cards.markup.CardView.render` takes `(card:typed.cards.Card)`, "
        "but the block passes it `Card` and then its context `CardContext`. Fix: Change the parameters of "
        "`typed.cards.markup.CardView.render` to start with `card:Card, context:CardContext`.",
        "render: CardView.render",
    ),
    # The order is the attributes, the context, then the inner content.
    "render takes the inner content before the context": (
        "markup/CardView.hx",
        (RENDER_FROM, RENDER_FROM.replace("context:CardContext, content:BlockContent", "content:BlockContent, context:CardContext")),
        "WPHX7408: `typed-cards/card` render function `typed.cards.markup.CardView.render` takes "
        "`(card:typed.cards.Card, content:BlockContent, context:typed....`, but the block "
        "passes it `Card` and then its context `CardContext`. Fix: Change the parameters of "
        "`typed.cards.markup.CardView.render` to start with `card:Card, context:CardContext`.",
        "render: CardView.render",
    ),
    # A stylesheet is a file of an asset root, written from the project root.
    "style outside the asset roots": (
        "Site.hx",
        (STYLE_LINE, STYLE_LINE.replace("assets/card.css", "src/typed/cards/card.css")),
        "WPHX7410: `typed-cards/card` `style` is `src/typed/cards/card.css`, which is outside the asset roots `assets`. "
        "Fix: Set `style` to the path of the block's stylesheet from the project root, such as `\"assets/card.css\"`.",
        'style: "src/typed/cards/card.css"',
    ),
    "style names no file": (
        "Site.hx",
        (STYLE_LINE, STYLE_LINE.replace("assets/card.css", "assets/missing.css")),
        "WPHX7410: `typed-cards/card` `style` is `assets/missing.css`, which is not a file. "
        "Fix: Set `style` to the path of the block's stylesheet from the project root, such as `\"assets/card.css\"`.",
        'style: "assets/missing.css"',
    ),
    # The view script runs in the browser: its function is editor-package code.
    "view script function in the markup package": (
        "Site.hx",
        (VIEW_LINE, "\t\t\t\tviewScript: CardView.render,\n"),
        "WPHX7602: `typed-cards/card` view script function `typed.cards.markup.CardView.render` is outside the editor "
        "package `typed.cards.editor`, which holds the plugin's browser code. Fix: Move `typed.cards.markup.CardView.render` "
        "into `typed.cards.editor`.",
        "viewScript: CardView.render",
    ),
    # @:native would make the PHP method the adapter calls differ from the checked Haxe method.
    "render renamed with @:native": (
        "markup/CardView.hx",
        (RENDER_FROM, RENDER_FROM.replace("\tpublic static", '\t@:native("view") public static')),
        "WPHX7028: `typed-cards/card` render function `typed.cards.markup.CardView.render` has `@:native`, so the generated "
        "PHP cannot call it by its name. Fix: Remove `@:native` from the declaration of `typed.cards.markup.CardView.render`.",
        "render: CardView.render",
    ),
    # Browser code cannot render on the server: the server compile sees the editor package as stubs.
    "render in the editor package": (
        "Site.hx",
        (RENDER_LINE, "\t\t\t\trender: CardEditor.edit\n"),
        "WPHX7021: `typed-cards/card` render function `typed.cards.editor.CardEditor.edit` is in the editor package "
        "`typed.cards.editor`, which runs in the browser. Fix: Move `typed.cards.editor.CardEditor.edit` out of "
        "`typed.cards.editor`.",
        "render: CardEditor.edit",
    ),
    # Server code cannot be an edit view: the editor compile sees the markup package as stubs.
    "edit view in the markup package": (
        "Site.hx",
        (EDIT_LINE, "\t\t\t\tedit: CardView.render,\n"),
        "WPHX7602: `typed-cards/card` edit view `typed.cards.markup.CardView.render` is in the markup package "
        "`typed.cards.markup`, whose code runs only on the server. Fix: Move `typed.cards.markup.CardView.render` into "
        "`typed.cards.editor`.",
        "edit: CardView.render",
    ),
}


# The code of each case: every check here has its own (wordpresshx._internal.PluginErrors).
NEGATIVE_CODES = {
    "render returns String": "WPHX7059",
    "render takes an attribute instead of the record": "WPHX7408",
    "render leaves out the context": "WPHX7408",
    "render takes the inner content before the context": "WPHX7408",
    "style outside the asset roots": "WPHX7410",
    "style names no file": "WPHX7410",
    "view script function in the markup package": "WPHX7602",
    "render renamed with @:native": "WPHX7028",
    "render in the editor package": "WPHX7021",
    "edit view in the markup package": "WPHX7602",
}


# A hook callback whose PHP adapter method takes the render adapter's name.
COLLIDING_HOOKS = "\t\thooks: [Hook.filter(Hooks.theTitle, Titles.renderCard)],\n"
COLLIDING_TITLES = """package typed.cards;

final class Titles {
\tpublic static function renderCard(title:String):String {
\t\treturn title;
\t}
}
"""


def install(project: Path) -> None:
    """The fixture's declaration, attributes, context, views, markup and stylesheet, with the static lane's note views in this package."""
    package = project / "src/typed/cards"
    for name in ("Site.hx", "Card.hx", "CardContext.hx"):
        shutil.copyfile(FIXTURE / name, package / name)
    (project / "assets").mkdir(exist_ok=True)
    shutil.copyfile(FIXTURE / "assets/card.css", project / "assets/card.css")
    for directory in ("editor", "markup"):
        target = package / directory
        target.mkdir(parents=True, exist_ok=True)
        for source in sorted((FIXTURE / directory).glob("*.*")):
            shutil.copyfile(source, target / source.name)
    for source in sorted(NOTE_FIXTURE.glob("*.hx")):
        text = source.read_text().replace("package typed.news.editor;", "package typed.cards.editor;")
        (package / "editor" / source.name).write_text(text)


# A React component with state of its own in an npm package, which CardEditor.hx uses.
METER_PACKAGE = {
    "package.json": '{"name": "title-meter", "version": "2.1.0", "license": "MIT", "type": "module", "main": "index.js", "types": "index.d.ts"}\n',
    "LICENSE": "MIT License\n\nCopyright (c) 2026 title-meter authors\n",
    "index.d.ts": 'import type { ReactElement } from "react";\n'
    "export declare function TitleMeter(props: { title: string }): ReactElement;\n",
    "index.js": 'import { useState } from "react";\nimport { jsx } from "react/jsx-runtime";\n'
    "export function TitleMeter({ title }) {\n  const [shown, setShown] = useState(false);\n"
    '  return jsx("button", {\n    type: "button",\n    className: "title-meter",\n    onClick: () => setShown(!shown),\n'
    '    children: shown ? `${title.length} characters` : "Title length",\n  });\n}\n',
}


def install_package(project: Path, environment: dict[str, str]) -> None:
    """Pack title-meter and install it as an author would; npm needs no registry for it."""
    source = project.parent / "title-meter"
    source.mkdir()
    for name, text in METER_PACKAGE.items():
        (source / name).write_text(text)
    quiet = {**environment, "npm_config_cache": str(project.parent / "npm-cache"), "npm_config_update_notifier": "false"}
    for arguments, directory in (
        (["pack", "--pack-destination", str(project.parent)], source),
        (["install", str(project.parent / "title-meter-2.1.0.tgz"), "--offline", "--ignore-scripts", "--no-audit", "--no-fund"], project),
    ):
        result = subprocess.run(["npm", *arguments], cwd=directory, env=quiet, text=True, capture_output=True, check=False)
        assert result.returncode == 0, f"npm {' '.join(arguments)} exited {result.returncode}\n{result.stdout}\n{result.stderr}"


def diagnostic(documents: list[dict[str, object]]) -> dict[str, object]:
    return next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]


def expect_typing_failure(runtime: Runtime, project: Path, case: str) -> str:
    relative, (old, new), expected, locate = NEGATIVE_CASES[case]
    path = project / "src/typed/cards" / relative
    site = project / "src/typed/cards/Site.hx"
    good = path.read_text()
    assert good.count(old) == 1, case
    path.write_text(good.replace(old, new, 1))
    edited_site = site.read_text()
    line = edited_site[: edited_site.index(locate)].count("\n") + 1
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
    finally:
        path.write_text(good)
    assert failure["code"] == NEGATIVE_CODES.get(case, "WPHX2002"), (case, failure)
    message = str(failure["message"])
    assert expected in message, (case, message)
    assert f"src/typed/cards/Site.hx:{line}:" in message, (case, message)
    assert str(project) not in message and "/Users/" not in message, (case, message)
    assert output_snapshot(project) == before, f"{case} changed the generated output"
    runtime.no_write += 1
    return message.splitlines()[0]


# Test-only project macro that rewrites the plan after the SDK wrote it. The editor compiles type Site too,
# and write no plan, so unlike test-plugin-production.py's macro, for a plugin without blocks, it skips them.
TAMPER_MACRO = """package typed.cards;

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

# The card's context field postId as the SDK writes it into the plan, and a rewrite that makes it a String.
PLANNED_POST_ID = '{"name":"postId","value":{"default":0,"type":"Int"}}'
TAMPERED_POST_ID = '{"name":"postId","value":{"default":"","type":"String"}}'


def expect_context_tamper(runtime: Runtime, project: Path) -> str:
    """A plan whose context record differs from the context class fails in the markup package's compile, before any PHP is written.

    The render adapter checks and defaults each context value by the plan's record, so a project macro that
    rewrote postId into a String would make the adapter pass a string where the render function takes an Int.
    """
    site = project / "src/typed/cards/Site.hx"
    tamper = project / "src/typed/cards/Tamper.hx"
    good_site = site.read_text()
    tamper.write_text(TAMPER_MACRO)
    site.write_text(good_site.replace(
        "final class Site {",
        f"@:build(typed.cards.Tamper.install('{PLANNED_POST_ID}', '{TAMPERED_POST_ID}'))\nfinal class Site {{",
        1,
    ))
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
    finally:
        tamper.unlink()
        site.write_text(good_site)
    message = str(failure["message"])
    assert failure["code"] == "WPHX7005", failure
    assert "src/typed/cards/CardContext.hx:" in message, message
    # The report quotes both from the first field that differs.
    assert (
        "WPHX7005: The plugin plan gives the block `typed-cards/card` the context field "
        '`{"name":"postId","value":{"default":"","type":"String"}},{"n...`, but the context class '
        '`typed.cards.CardContext` declares `{"name":"postId","value":{"default":0,"type":"Int"}},{"name"...`.'
    ) in message, message
    assert output_snapshot(project) == before, "the tampered context changed the generated output"
    runtime.no_write += 1
    return message.splitlines()[0]


def expect_stylesheet_refusals(runtime: Runtime, project: Path) -> dict[str, str]:
    """wphx publishes only the project's own UTF-8 stylesheet, from an asset root, whatever the plan says.

    A symbolic link in an asset root is refused with the project's inputs, before any compile (WPHX1008);
    text that is not UTF-8 fails when wphx reads it (WPHX3508); a plan rewritten to point outside the asset
    roots fails the plan check, and one whose stylesheet or view script function differs from what the
    editor compiles wrote and called fails their cross-checks (WPHX3301). None changes the output.
    """
    stylesheet = project / "assets/card.css"
    good = stylesheet.read_bytes()
    before = output_snapshot(project)
    refused: dict[str, str] = {}

    def refusal(code: str, text: str, exit_code: int = 5) -> str:
        documents = runtime.command(project, "build", expected=exit_code)
        failure = diagnostic(documents)
        assert failure["code"] == code and text in str(failure["message"]), failure
        assert output_snapshot(project) == before, f"a refused stylesheet changed the output: {failure}"
        runtime.no_write += 1
        return str(failure["message"]).splitlines()[0]

    linked = project / "assets/real-card.css"
    linked.write_bytes(good)
    stylesheet.unlink()
    stylesheet.symlink_to("real-card.css")
    try:
        refused["symbolic link"] = refusal("WPHX1008", "symlink effective input is forbidden: assets/card.css", 3)
    finally:
        stylesheet.unlink()
        linked.unlink()
        stylesheet.write_bytes(good)
    stylesheet.write_bytes(good + b"/* \xff */\n")
    try:
        refused["not UTF-8"] = refusal("WPHX3508", "block stylesheet assets/card.css is not UTF-8 text")
    finally:
        stylesheet.write_bytes(good)
    site = project / "src/typed/cards/Site.hx"
    tamper = project / "src/typed/cards/Tamper.hx"
    good_site = site.read_text()
    tamper.write_text(TAMPER_MACRO)
    # (case, text in the SDK-written plan, replacement, code, message): each rewrite fails before any output.
    rewrites = (
        # The path pattern refuses a `..` segment, and the root check a path that is outside every asset root.
        ("plan path with ..", '"style":"assets/card.css"', '"style":"assets/../src/typed/cards/Site.css"', "WPHX3301",
         "plugin block typed-cards/card stylesheet is not the path of a .css file in an asset root"),
        ("plan path outside the asset roots", '"style":"assets/card.css"', '"style":"src/typed/cards/card.css"', "WPHX3301",
         "plugin block typed-cards/card stylesheet is not the path of a .css file in an asset root"),
        # block.json, from the editor compile, still names the stylesheet that the rewritten plan drops.
        ("plan without the stylesheet that block.json names", '"style":"assets/card.css"', '"style":null', "WPHX3301",
         "the plugin plan and the editor compile's block.json differ in the context, stylesheet or view script of typed-cards/card"),
        # The view script's compile calls the function that Site.hx names, not the plan's.
        ("plan with another view script function", '"viewScript":"typed.cards.editor.CardFront.start"',
         '"viewScript":"typed.cards.editor.CardEditor.announce"', "WPHX3301",
         "the plugin plan records the view script functions typed-cards/card typed.cards.editor.CardEditor.announce, but the "
         "view script's compile calls typed-cards/card typed.cards.editor.CardFront.start"),
    )
    try:
        for case, original, replacement, code, message in rewrites:
            site.write_text(good_site.replace(
                "final class Site {", f"@:build(typed.cards.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{", 1
            ))
            refused[case] = refusal(code, message)
    finally:
        tamper.unlink()
        site.write_text(good_site)
    return refused


VIEW_FUNCTION = "\tpublic static function start():Void {\n"
CONTEXT_READ = "in query {context.queryId}</p>"


def expect_undeclared_context_read(runtime: Runtime, project: Path) -> str:
    """Markup that reads a context value its context class does not declare fails at that read: usesContext lists only the declared ones."""
    view = project / "src/typed/cards/markup/CardView.hx"
    good = view.read_text()
    assert good.count(CONTEXT_READ) == 1
    view.write_text(good.replace(CONTEXT_READ, "in query {context.templateSlug}</p>", 1))
    edited = view.read_text()
    line = edited[: edited.index("context.templateSlug")].count("\n") + 1
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
    finally:
        view.write_text(good)
    assert failure["code"] == "WPHX2002", failure
    message = str(failure["message"])
    assert f"src/typed/cards/markup/CardView.hx:{line}:" in message and "typed.cards.CardContext has no field templateSlug" in message, message
    assert output_snapshot(project) == before, "the undeclared context read changed the generated output"
    runtime.no_write += 1
    return message.splitlines()[0]


def expect_view_refusal(runtime: Runtime, project: Path, source: str = "CardFront.hx") -> str:
    """A view script function that uses a block editor package would bring it to public pages: WPHX3504."""
    front = project / "src/typed/cards/editor" / source
    good = front.read_text()
    assert good.count(VIEW_FUNCTION) == 1
    # PlainText, a component of @wordpress/block-editor, as a value: the view script imports that package.
    front.write_text(good.replace(VIEW_FUNCTION, VIEW_FUNCTION + "\t\tjs.Browser.console.log(wordpress.hx.gutenberg.block.PlainText);\n", 1))
    before = output_snapshot(project)
    try:
        event = next(value for value in runtime.command(project, "build", expected=5) if value.get("event") == "diagnostic")
    finally:
        front.write_text(good)
    failure = event["payload"]["diagnostic"]
    assert failure["code"] == "WPHX3504" and event["stage"] == "asset-build", event
    message = str(failure["message"])
    assert (
        "the view script depends on script handle wp-block-editor, which is part of the block editor, but the view script "
        "runs on the public pages"
    ) in message, message
    assert output_snapshot(project) == before, "the refused view script changed the generated output"
    runtime.no_write += 1
    return message


# case: (code, (file in the editor package, old, new) edits, (file, line's text in the edited file, message) reports). An edit
# without an old text writes a new file. A report without a line's text names the file alone, as no line is certain there. The
# messages of TypeScript itself are pinned only as far as they name the mistake.
COMPONENT_CASES: dict[str, tuple[str, tuple[tuple[str, str, str], ...], tuple[tuple[str, str, str], ...]]] = {
    "the view passes a prop that the extern lacks": (
        "WPHX2002",
        (("CardEditor.hx", '\t\t\t\tlabel="Item count"\n', '\t\t\t\tlable="Item count"\n'),),
        (("CardEditor.hx", 'lable="Item count"', "unknown prop lable on <CountStars>"),),
    ),
    # The component wants a prop that the extern lacks: an error at the tag. The imports are errors of the .tsx file.
    "the component and the extern disagree, and the component imports what wphx does not bundle": (
        "WPHX3509",
        (
            ("CountStars.tsx", "  label: string;\n", "  label: string;\n  size: number;\n"),
            ("CountStars.tsx", 'import { useState } from "react";\n',
             'import { useState } from "react";\nimport clsx from "clsx";\nimport "./stars.css";\n'),
        ),
        (
            ("CardEditor.hx", "<CountStars", "Property 'size' is missing in type"),
            ("CountStars.tsx", 'from "clsx"', "Cannot find module 'clsx' or its corresponding type declarations. "
             "`clsx` is not under `dependencies` in `package.json`."),
            ("CountStars.tsx", '"./stars.css"', "Cannot find module './stars.css'"),
        ),
    ),
    # A wrong call has no line, whatever tag stands before it. Two tags have none either: Genes writes the inlined one first.
    # Of several externs for one file, the one with the wrong export has the line.
    "the extern names an export that the component lacks, and mistakes whose line is not certain": (
        "WPHX3509",
        (
            ("CountStars.hx", "extern function CountStars(props:CountStarsProps):BrowserNode;\n",
             "extern function CountStars(props:CountStarsProps):BrowserNode;\n"
             '\n@:jsRequire("src/typed/cards/editor/CountStars.tsx", "starText")\nextern function starText(count:String):String;\n'
             '\n@:jsRequire("src/typed/cards/editor/CountStars.tsx", "Memoo")\nextern function Memo(props:CountStarsProps):BrowserNode;\n'),
            ("CountStars.tsx", "  label: string;\n", "  label: string;\n  size: number;\n"),
            ("CountStars.tsx", 'import { useState } from "react";\n',
             'import { useState } from "react";\nexport const starText = (count: number) => "★".repeat(count);\n'),
            ("CardEditor.hx", "\t\t\t{ServerPreview.of(props)}\n", "\t\t\t{more()}\n"
             '\t\t\t{starText("3")}\n\t\t\t<Memo count={1} label="Memo" onCount={_ -> {}} />\n\t\t\t{ServerPreview.of(props)}\n'),
            ("CardEditor.hx", ">Typed cards sidebar</p>;\n\t}\n",
             '>Typed cards sidebar</p>;\n\t}\n'
             '\n\tstatic inline function more():BrowserNode {\n'
             '\t\treturn <CountStars count={2} label="More" onCount={_ -> {}} />;\n\t}\n'),
        ),
        (
            ("CountStars.hx", '"Memoo"', "has no exported member"),
            ("CardEditor.hx", "", "Argument of type 'string' is not assignable to parameter of type 'number'"),
            ("CardEditor.hx", "", "Property 'size' is missing in type"),
        ),
    ),
    # What TypeScript does not refuse, the bundler does, also in a file that only the component imports.
    "the component gets an npm package past TypeScript": (
        "WPHX3510",
        (
            ("CountStars.tsx", 'import { useState } from "react";\n',
             'import { useState } from "react";\n// @ts-ignore\nimport deepmerge from "deepmerge";\nimport { parts } from "./parts";\n'
             'console.log(deepmerge, parts);\n'),
            ("parts.ts", "",
             'import { check } from "@wordpress/icons";\ndeclare const require: (name: string) => unknown;\n'
             'export const parts = [\n  check,\n  require("clsx"),\n  // @ts-ignore\n  import("colord"),\n  require("!!babel-loader!./parts"),\n];\n'),
        ),
        (
            ("CountStars.tsx", 'from "deepmerge"', "`deepmerge` is not under `dependencies` in `package.json`"),
            ("parts.ts", 'from "@wordpress/icons"', "`@wordpress/icons` is not a script that WordPress loads"),
            ("parts.ts", '"clsx"', "`clsx` is not under `dependencies` in `package.json`"),
            ("parts.ts", '"colord"', "`colord` is not under `dependencies` in `package.json`"),
            ("parts.ts", '"!!babel-loader', "`!!babel-loader!./parts` is not a script that WordPress loads"),
        ),
    ),
    "@:jsRequire names no file of the project": (
        "WPHX7621",
        (
            (
                "CountStars.hx",
                "extern function CountStars(props:CountStarsProps):BrowserNode;\n",
                "extern function CountStars(props:CountStarsProps):BrowserNode;\n"
                '@:jsRequire("./CountStars", "CountStars") extern function Relative(props:CountStarsProps):BrowserNode;\n'
                '@:jsRequire("src/typed/cards/editor/CountStar.tsx") extern function Missing(props:CountStarsProps):BrowserNode;\n'
                '@:jsRequire("src/typed/cards/editor/countStars.tsx") extern function Lower(props:CountStarsProps):BrowserNode;\n'
                '@:jsRequire("raw-loader!chart-kit", "Sparkline") extern function Package(props:CountStarsProps):BrowserNode;\n',
            ),
        ),
        (
            ("CountStars.hx", "function Relative", "WPHX7621: `@:jsRequire` names `./CountStars`, a path that means another file in each "
             'module that uses it. Fix: Write the path of the `.ts` or `.tsx` file from the project root, such as '
             '`@:jsRequire("src/typed/cards/editor/CountStars.tsx", ...)`.'),
            ("CountStars.hx", "function Missing", "WPHX7621: `@:jsRequire` names `src/typed/cards/editor/CountStar.tsx`, which is not a file."),
            ("CountStars.hx", "function Lower", "WPHX7064: `@:jsRequire` names `src/typed/cards/editor/countStars.tsx`, which is named "
             "`src/typed/cards/editor/CountStars.tsx` on disk."),
            ("CountStars.hx", "function Package", "WPHX7622: `@:jsRequire` names `raw-loader!chart-kit`, which is neither a file nor an npm package."),
        ),
    ),
}


def expect_component_refusals(runtime: Runtime, project: Path) -> dict[str, str]:
    """A mistake between the card's edit view and its TypeScript component fails at the line that holds it, on either side."""
    package = project / "src/typed/cards/editor"
    names = ("CardEditor.hx", "CountStars.hx", "CountStars.tsx")
    good = {name: (package / name).read_text() for name in names}
    before = output_snapshot(project)
    refused: dict[str, str] = {}
    for case, (code, edits, reports) in COMPONENT_CASES.items():
        edited = dict(good)
        for name, old, new in edits:
            if not old:
                edited[name] = new
                continue
            assert edited[name].count(old) == 1, (case, old)
            edited[name] = edited[name].replace(old, new)
        try:
            for name, text in edited.items():
                (package / name).write_text(text)
            failure = diagnostic(runtime.command(project, "build", expected=5))
        finally:
            for name in edited:
                if name in good:
                    (package / name).write_text(good[name])
                else:
                    (package / name).unlink(missing_ok=True)
        message = str(failure["message"])
        assert failure["code"] == code, (case, failure)
        for name, locate, expected in reports:
            place = f"src/typed/cards/editor/{name}:"
            if locate:
                place += str(edited[name][: edited[name].index(locate)].count("\n") + 1) + ":"
            else:
                place += " "
            found = [entry for entry in message.splitlines() if expected in entry]
            assert found and all(entry.startswith(place) for entry in found), (case, place, expected, message)
        assert str(project) not in message and "/Users/" not in message, (case, message)
        assert output_snapshot(project) == before, f"{case} changed the generated output"
        runtime.no_write += 1
        refused[case] = message.splitlines()[0]
    return refused


def expect_adapter_name_collision(runtime: Runtime, project: Path) -> str:
    """A hook callback named like the render adapter fails at the block, before any PHP is written."""
    site = project / "src/typed/cards/Site.hx"
    titles = project / "src/typed/cards/Titles.hx"
    good_site = site.read_text()
    site.write_text(good_site.replace("\t\tblocks: [\n", COLLIDING_HOOKS + "\t\tblocks: [\n", 1))
    titles.write_text(COLLIDING_TITLES)
    edited = site.read_text()
    line = edited[: edited.index("Blocks.dynamicBlock(Card")].count("\n") + 1
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
    finally:
        site.write_text(good_site)
        titles.unlink()
    assert failure["code"] == "WPHX7031", failure
    message = str(failure["message"])
    assert (
        "WPHX7031: `typed.cards.Titles.renderCard` has the name of `renderCard`, the method that the generated PHP "
        "declares to render the block `typed-cards/card`. Fix: Rename `typed.cards.Titles.renderCard`, such as to "
        "`renderCardCallback`." in message
    ), message
    assert f"src/typed/cards/Site.hx:{line}:" in message, message
    assert output_snapshot(project) == before, "the name collision changed the generated output"
    runtime.no_write += 1
    return message.splitlines()[0]


# A server class whose hook body needs a system platform: the server compiles type it, and the
# editor compile types it as JavaScript because Site.hx imports it by name.
CLOCK = """package typed.cards.server;

final class Clock {
\tpublic static function tick():Void {
\t\tif (Sys.time() < 0) {
\t\t\tthrow "clock";
\t\t}
\t}
}
"""
CLOCK_IMPORT = "import typed.cards.server.Clock;\n"
CLOCK_HOOK = "\t\thooks: [Hook.action(Hooks.init, Clock.tick)],\n"


def expect_server_module_hint(runtime: Runtime, project: Path) -> str:
    """Unguarded platform-only server code fails the editor compile at its import in Site.hx, then Haxe's own error."""
    site = project / "src/typed/cards/Site.hx"
    clock = project / "src/typed/cards/server/Clock.hx"
    good_site = site.read_text()
    edited = good_site.replace("import wordpresshx.WordPress;\n", CLOCK_IMPORT + "import wordpresshx.WordPress;\n", 1)
    edited = edited.replace("\t\tblocks: [\n", CLOCK_HOOK + "\t\tblocks: [\n", 1)
    site.write_text(edited)
    clock.parent.mkdir()
    clock.write_text(CLOCK)
    line = edited[: edited.index(CLOCK_IMPORT)].count("\n") + 1
    before = output_snapshot(project)
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
    finally:
        site.write_text(good_site)
        shutil.rmtree(clock.parent)
    assert failure["code"] == "WPHX2002", failure
    lines = str(failure["message"]).splitlines()
    assert lines[0] == (
        f"src/typed/cards/Site.hx:{line}: characters 8-32 : typed.cards.server.Clock is server code that the editor "
        "compile types as JavaScript, because it types the entry point typed.cards.Site for the browser; guard its "
        "platform-only code (such as Sys, sys.io, or php) with #if php or #if sys, or import it from code that only "
        "the server compiles type"
    ), lines
    assert any(
        entry.startswith("src/typed/cards/server/Clock.hx:5:") and "requires a system platform" in entry for entry in lines
    ), lines
    assert output_snapshot(project) == before, "the unguarded server module changed the generated output"
    runtime.no_write += 1
    return lines[0]


def check_lane_preludes(runtime: Runtime, project: Path) -> None:
    """Each lane's import.hx reaches only its own lane's compiles.

    `wphx new plugin` wrote editor/import.hx and markup/import.hx, and Site.hx
    imports views of the one and the render function of the other. An import
    of a missing type that only a server compile reads (`#if !js`) goes into
    the editor package's file, and one that only the editor compile, which
    targets JavaScript, reads (`#if js`) into the markup package's: `wphx check`
    passes. Swapped, each fails at its own import.hx, so each file is read by
    its own lane.
    """
    package = project / "src/typed/cards"
    editor, markup = package / "editor/import.hx", package / "markup/import.hx"
    originals = {path: path.read_text() for path in (editor, markup)}
    server_only = "#if !js\nimport does.not.ExistServer;\n#end\n"
    browser_only = "#if js\nimport does.not.ExistBrowser;\n#end\n"
    before = output_snapshot(project)
    try:
        editor.write_text(originals[editor] + server_only)
        markup.write_text(originals[markup] + browser_only)
        runtime.command(project, "check")
        for lane, path, probe, missing in (
            ("editor", editor, browser_only, "does.not.ExistBrowser"),
            ("markup", markup, server_only, "does.not.ExistServer"),
        ):
            for other, text in originals.items():
                other.write_text(text)
            path.write_text(originals[path] + probe)
            failure = diagnostic(runtime.command(project, "check", expected=5))
            assert failure["code"] == "WPHX2002" and missing in str(failure["message"]), failure
            assert f"src/typed/cards/{lane}/import.hx" in json.dumps(failure), failure
    finally:
        for path, text in originals.items():
            path.write_text(text)
    assert output_snapshot(project) == before, "a check with a probe in an import.hx changed the output"
    runtime.no_write += 1


def check_dev_starts(runtime: Runtime, built: Path, evidence: Path) -> None:
    """`wphx dev` accepts every file of the plugin, and goes on to start WordPress, which needs Docker (here a stand-in that fails)."""
    commands = evidence / "failing-docker"
    commands.mkdir()
    (commands / "docker").write_text("#!/bin/sh\nexit 1\n")
    (commands / "docker").chmod(0o755)
    project = evidence / "dev" / SLUG
    shutil.copytree(built, project, symlinks=True)
    environment = {**runtime.environment, "PATH": f"{commands}:{runtime.environment['PATH']}"}
    session = plugin_production.DevSession(Runtime(runtime.entry.parent, environment, runtime.entry.name), project, services=True)
    try:
        _, event = session.wait_for("diagnostic", timeout=120)
        failure = event["payload"]["diagnostic"]
        # WPHX2332 would be a file that dev does not know.
        assert failure["code"] == "WPHX2330" and "Docker" in failure["message"], failure
        assert any(value["event"] == "service-starting" for value in session.events), session.events
    finally:
        session.stop()


def check_view_entries(project: Path) -> dict[str, str]:
    """Use the packaged block references and check that neither entry carries the other's behavior."""
    plugin = project / "build/wordpress" / SLUG
    versions = {}
    markers = {"card": "data-typed-cards-view", "note": "data-typed-notes-view"}
    sources = {"shared": "ViewLabel.hx", "block-card": "CardFront.hx", "block-note": "NoteFront.hx"}
    for name, marker in markers.items():
        block = json.loads((plugin / "blocks" / name / "block.json").read_text())
        assert block["viewScript"] == ["file:../../view/shared.js", f"file:../../view/block-{name}.js"], block
        for part in ("shared", f"block-{name}"):
            path = plugin / "view" / part
            handle = f"wphx-{SLUG}-view--{part}"
            dependencies, versions[part] = import_module("test-plugin-blocks").parse_asset(path.with_suffix(".asset.php"), handle)
            assert dependencies == ["wp-i18n"], (part, dependencies)
            source = path.with_suffix(".js").read_text()
            assert ("Reading notes" in source) == (part == "shared"), part
            assert {value for value in markers.values() if value in source} == (set() if part == "shared" else {marker})
            source_map = json.loads((project / "dist/typed-cards-source-maps/view" / (part + ".js.map")).read_text())
            assert source_map["x_wordpresshx"] == {"plugin": SLUG, "script": f"view/{part}.js", "version": versions[part]}
            assert f"wphx://{SLUG}/src/typed/cards/editor/{sources[part]}" in source_map["sources"], part
    return versions


def combined_view_size(runtime: Runtime, project: Path) -> int:
    """Measure the two callbacks in the existing one-entry layout, on this toolchain."""
    editor = project / "src/typed/cards/editor"
    for name in ("CardFront.hx", "NoteFront.hx"):
        front = editor / name
        source = front.read_text()
        assert source.count(VIEW_FUNCTION) == 1
        front.write_text(source.replace(VIEW_FUNCTION, VIEW_FUNCTION + "\t\tViewLabel.mark();\n"))
    card = editor / "CardFront.hx"
    original = card.read_text()
    card.write_text(original.replace(VIEW_FUNCTION, VIEW_FUNCTION + "\t\tNoteFront.start();\n"))
    try:
        runtime.command(project, "build")
        script = project / "build/wordpress" / SLUG / "view/view.js"
        assert all(marker in script.read_text() for marker in ("data-typed-cards-view", "data-typed-notes-view", "Reading notes"))
        return script.stat().st_size
    finally:
        card.write_text(original)


def build_with_loader(runtime: Runtime, project: Path) -> tuple[int, dict[str, int]]:
    """Keep the markup-only build's goldens, then package a loader for the real WordPress Query Loop."""
    package = project / "src/typed/cards"
    site = package / "Site.hx"
    view = package / "markup/CardView.hx"
    shutil.copyfile(FIXTURE / "CardLoader.hx", package / "CardLoader.hx")
    site.write_text(site.read_text().replace(RENDER_LINE, "\t\t\t\tload: CardLoader.load,\n" + RENDER_LINE))
    signature = RENDER_FROM.replace("content:BlockContent", "content:BlockContent, loaded:{final title:String;}")
    view.write_text(view.read_text().replace(RENDER_FROM, signature).replace("card.title", "loaded.title"))
    # Reusing the attributes parameter as the context parameter in a rewritten plan
    # must fail before changing the published markup-only plugin.
    original = site.read_text()
    tamper = package / "Tamper.hx"
    before = output_snapshot(project)
    tamper.write_text(TAMPER_MACRO)
    site.write_text(original.replace(
        "final class Site {",
        """@:build(typed.cards.Tamper.install('"contextName":"where"', '"contextName":"card"'))\nfinal class Site {""",
        1,
    ))
    try:
        failure = diagnostic(runtime.command(project, "build", expected=5))
    finally:
        tamper.unlink()
        site.write_text(original)
    assert failure["code"] == "WPHX3301" and "distinct attributes parameter" in str(failure["message"]), failure
    assert output_snapshot(project) == before, "a duplicate loader parameter changed the published output"
    runtime.no_write += 1

    # PHP constructs the context positionally. Swapping two Int fields only in that
    # target would silently make a loader use the query ID as its post ID.
    context = package / "CardContext.hx"
    declared = context.read_text()
    fields = '\tpublic final postId = 0;\n\tpublic final postType = "";\n\tpublic final queryId = 0;'
    reversed_ids = '\tpublic final queryId = 0;\n\tpublic final postType = "";\n\tpublic final postId = 0;'
    assert fields in declared
    custom = fields + """
    public function new(queryId:Int = 0, postType:String = "", postId:Int = 0) {
        this.queryId = queryId;
        this.postType = postType;
        this.postId = postId;
    }"""
    for php_fields, reason in ((reversed_ids, "context field"), (custom, "context constructor")):
        context.write_text(declared.replace(fields, f"\t#if php\n{php_fields}\n\t#else\n{fields}\n\t#end"))
        try:
            failure = diagnostic(runtime.command(project, "build", expected=5))
        finally:
            context.write_text(declared)
        assert failure["code"] == "WPHX7005" and reason in str(failure["message"]), failure
        assert output_snapshot(project) == before, f"a changed {reason} changed the published output"
        runtime.no_write += 1

    # Compare the same two callbacks together and split, with the shared runtime
    # counted in full for a page that has only the card. Tiny views can cost more.
    combined = combined_view_size(runtime, project)
    site.write_text(original.replace("edit: NoteViews.edit,", "viewScript: typed.cards.editor.NoteFront.start,\n\t\t\t\tedit: NoteViews.edit,"))
    runtime.command(project, "build")
    plugin = project / "build/wordpress" / SLUG
    assert_public_plugin_permissions(plugin)
    files = [path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()]
    count = import_module("test-plugin-blocks").assert_package_holds(project, SLUG, files)
    card = sum((plugin / "view" / name).stat().st_size for name in ("shared.js", "block-card.js"))
    assert card < combined, (card, combined)
    return count, {"combined": combined, "cardPage": card}


def build(runtime: Runtime, evidence: Path) -> dict[str, object]:
    """Build the dynamic block plugin, check it, and return what the WordPress lane needs."""
    expected_asset = json.loads((FIXTURE / "expected/editor-asset.json").read_text())
    parent = evidence / "dynamic"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    install(project)
    install_package(project, runtime.environment)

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
        "blocks/card/block.json",
        # The card's stylesheet beside its block.json; the note has none.
        "blocks/card/style.css",
        "blocks/note/block.json",
        "editor/editor.js",
        "editor/editor.asset.php",
        # The editor entries' script, separate from the blocks' script.
        "editor/extensions.js",
        "editor/extensions.asset.php",
        # The view script, which the card's block.json names; the note's names none.
        "view/view.js",
        "view/view.asset.php",
        # The licenses of the projects whose code is in the plugin; title-meter is in editor.js.
        "third-party-licenses.txt",
    ]
    assert sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()) == sorted(plugin_files)
    assert_public_plugin_permissions(plugin)
    blocks = import_module("test-plugin-blocks")
    zip_entries = blocks.assert_package_holds(project, SLUG, plugin_files)
    check_dev_starts(runtime, project, evidence)

    for directory, golden in (("card", "block.json"), ("note", "note-block.json")):
        expected = json.loads((FIXTURE / "expected" / golden).read_text())
        metadata_bytes = (plugin / "blocks" / directory / "block.json").read_bytes()
        assert json.loads(metadata_bytes) == expected, metadata_bytes
        assert metadata_bytes == (json.dumps(expected, sort_keys=True, separators=(",", ":")) + "\n").encode()
    dependencies, version = blocks.parse_asset(plugin / "editor/editor.asset.php", "wphx-typed-cards-editor")
    assert dependencies == expected_asset["dependencies"], dependencies
    script = (plugin / "editor/editor.js").read_text()
    assert "window.wp.blocks" in script, "bundle does not use the WordPress blocks global"
    # Site.hx declares the card first, so the editor script registers it first.
    assert 0 <= script.index('"typed-cards/card"') < script.index('"typed-cards/note"'), "bundle does not register both blocks in order"
    # The editor compile names the render function but never types it, and the declaration itself is not part of the script.
    for server_name in ("CardView", "ServerMarkup", "esc_html", "Site", "WordPress.plugin"):
        assert server_name not in script, f"server code reached editor.js: {server_name}"
    # The TypeScript component is in the bundle, and React is not: the component uses WordPress's copy.
    assert "count-stars is-" in script and "window.React" in script, "editor.js lacks the TypeScript component"
    # So is the component of the npm package, whose license is beside it.
    assert "title-meter" in script and "title-meter" not in (plugin / "view/view.js").read_text(), "title-meter is not in editor.js alone"
    assert "\ntitle-meter 2.1.0\nLicense: MIT\n" in (plugin / "third-party-licenses.txt").read_text()
    # The preview is WordPress's own component, through the wp.serverSideRender global.
    assert "window.wp.serverSideRender" in script, "editor.js does not use ServerSideRender from the WordPress global"
    # The block script registers the views; only the view script runs the card's viewScript function.
    assert "data-typed-cards-view" not in script, "the card's view script function reached editor.js"

    # The stylesheet is the project's file, byte for byte.
    assert (plugin / "blocks/card/style.css").read_bytes() == (FIXTURE / "assets/card.css").read_bytes()
    expected_view = json.loads((FIXTURE / "expected/view-asset.json").read_text())
    view_dependencies, _ = blocks.parse_asset(plugin / "view/view.asset.php", "wphx-typed-cards-view")
    assert view_dependencies == expected_view["dependencies"], view_dependencies
    view_script = (plugin / "view/view.js").read_text()
    assert "data-typed-cards-view" in view_script and 'getElementsByClassName("typed-card")' in view_script, view_script
    for editor_name in ("registerBlockType", "window.wp.blocks", "window.wp.blockEditor", "serverSideRender", "CardEditor", "esc_html"):
        assert editor_name not in view_script, f"editor or server code reached view.js: {editor_name}"

    for name, relative in (
        ("PrivateBridge.php", "includes/PrivateBridge.php"),
        ("CardView.php", CARD_VIEW_PATH),
    ):
        actual = (plugin / relative).read_text()
        assert actual == (FIXTURE / "expected" / name).read_text(), f"{relative} differs from the reviewed golden {name}:\n{actual}"
    assert (plugin / "includes/register-adapters.php").read_text() == (
        "<?php\n\ndeclare(strict_types=1);\n\n"
        "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n"
        # The editor extensions script is enqueued in the block editor; block.json registers the block script.
        "\\add_action( 'enqueue_block_editor_assets', array( \\Typed\\Cards\\PrivateBridge::class, 'enqueueEditorExtensions' ), 10, 0 );\n"
        "\\add_action( 'init', array( \\Typed\\Cards\\PrivateBridge::class, 'registerBlocks' ), 10, 0 );\n"
    )
    assert (plugin / "includes/autoload.php").read_text() == (
        "<?php\n\ndeclare(strict_types=1);\n\n"
        "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n"
        "spl_autoload_register( static function (string $class_name): void {\n"
        "\t$class_files = array(\n"
        f"\t\t'Typed\\\\Cards\\\\Markup\\\\Hx_5_typed_5_cards_6_markup_8_CardView' => __DIR__ . '/{CARD_VIEW_PATH.removeprefix('includes/')}',\n"
        "\t);\n"
        "\tif ( isset( $class_files[ $class_name ] ) ) {\n\t\trequire_once $class_files[ $class_name ];\n\t}\n"
        "} );\n"
        "require_once __DIR__ . '/Bootstrap.php';\n"
        "require_once __DIR__ . '/PrivateBridge.php';\n"
        "require_once __DIR__ . '/register-adapters.php';\n"
    )
    emission = json.loads((project / "build/wordpress/.wphx/plugin-emission.json").read_text())
    assert emission["blocks"] == [
        {"directory": "blocks/card", "name": BLOCK},
        {"directory": "blocks/note", "name": NOTE_BLOCK},
    ], emission["blocks"]
    assert emission["privateRuntime"] is None and emission["markup"]["package"] == "typed.cards.markup", emission
    quality = json.loads((project / "build/wordpress/.wphx/php-quality.json").read_text())
    assert quality["checks"]["publicPhpFileCount"] == 6 and quality["checks"]["privatePhpFileCount"] == 0, quality["checks"]

    check_lane_preludes(runtime, project)
    negatives = {case: expect_typing_failure(runtime, project, case) for case in NEGATIVE_CASES}
    negatives["view script function that uses the block editor"] = expect_view_refusal(runtime, project)
    negatives["markup reads a context value its class does not declare"] = expect_undeclared_context_read(runtime, project)
    negatives["plan rewrites a context value's type"] = expect_context_tamper(runtime, project)
    for case, message in expect_stylesheet_refusals(runtime, project).items():
        negatives[f"stylesheet: {case}"] = message
    negatives.update(expect_component_refusals(runtime, project))
    negatives["render adapter name taken by a hook callback"] = expect_adapter_name_collision(runtime, project)
    negatives["unguarded system code in a server module that Site.hx imports"] = expect_server_module_hint(runtime, project)
    browser_emission = next(
        value
        for value in documents
        if value.get("event") == "stage-completed" and value.get("stage") == "browser-emission"
    )
    # The build names each block it registers, which posts store, and each editor entry, whose
    # sidebar name WordPress stores in each user's editor preferences.
    assert browser_emission["payload"]["reason"] == (
        "Genes typed the editor views and block.json of the blocks typed-cards/card, typed-cards/note, and the editor "
        "entries onLoad typed.cards.editor.CardEditor.announce, sidebar typed-cards-card-editor"
    ), browser_emission
    asset_build = next(value for value in documents if value.get("event") == "stage-completed" and value.get("stage") == "asset-build")
    assert asset_build["payload"]["reason"] == (
        "@wordpress/scripts bundled editor/editor.js and editor/extensions.js and view/view.js with their asset files"
    ), asset_build
    loader_entries, view_bytes = build_with_loader(runtime, project)
    negatives["second view imports editor code"] = expect_view_refusal(runtime, project, "NoteFront.hx")
    return {
        "plugin": plugin,
        "slug": SLUG,
        "block": BLOCK,
        "noteBlock": NOTE_BLOCK,
        "version": version,
        "dependencies": dependencies,
        "viewVersions": check_view_entries(project),
        "summary": {"negativeCases": negatives, "editorDependencies": dependencies, "zipEntries": zip_entries, "loaderZipEntries": loader_entries, "viewBytes": view_bytes},
    }
