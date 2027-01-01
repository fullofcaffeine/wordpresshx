#!/usr/bin/env python3
"""Ask Haxe about the code inside WordPress.plugin as an editor does.

An editor learns about Haxe code from display requests: the Haxe language
server of VS Code sends each one to Haxe as JSON-RPC, the argument of
`--display`, such as `{"method": "display/hover", "params": {"file": ...,
"offset": ...}}`. Haxe answers while it types the code at the cursor; a
request whose compile fails answers with the error instead. The language
server keeps a Haxe compile server; here each request runs in its own Haxe
process.

The hooks plugin is test/display-requests, laid out as `wphx new plugin`
lays out a project (`src/<package>/Site.hx` and `test/`), with a hooks list
of five entries, a route, a settings page and an activation callback. Its
requests are compiled with the arguments of wphx's typing compile: those
that CompilerRunner.typePlugin passes (PluginMacroRuntime.compilerArguments,
with the project API from its source tree; the plugin has no markup or
editor package, so CompilerRunner.serverArguments adds nothing) and the
lines of the scaffold's `.wphx/bootstrap/project.hxml`
(ScaffoldProjection.hxml).

Every request must answer, and its answer must be the hand-written one
below:

- hover on the hook and the callback of entries after the first, on a
  `Priority` constant, on the route handler and on the capability of its
  permission, on a sanitize method of the settings page, on an entry after
  a mistake in the entry before it, and on an entry after one that has no
  arguments yet (`Hook.filter()`, which Haxe refused before the macro ran
  while the hook was a required argument);
- completion after `Hook.`, after `Hooks.` in the hook of an entry whose
  callback follows, in an entry being typed that has no callback yet, and
  of the option names of `WordPress.plugin`, of a route and of its ability;
- completion after `CoreHooks.`, its 1,494 core hook fields,
  within CORE_HOOKS_BOUND seconds: a few hand-picked fields, and none of the
  lists that the macro reads. While `CoreHooks` was a class, Haxe 4.3.7 put
  the whole class into each item, and this request did not answer in 30
  minutes;
- signature help inside `Hook.filter(`, in a written entry and in one being
  typed;
- go-to-definition of a callback and of a hook field of `Hooks` and of
  `CoreHooks`;
- the usages of a `Priority` constant, of a callback and of the activation
  callback, asked in JSON-RPC and in the command-line form
  `file@offset@usage`, in which Haxe defines no `display`, and once without
  wphx's init macro (`WordPress.retypeProjectSources`), as a hand-written
  editor configuration may leave it out: a usages request then types the
  API's macro modules without inlining, and the macro interpreter sets their
  statics in the order they are declared (PluginPlanRules.MAX_POST_TYPE).

No display request may write the plugin plan. The editor's diagnostics
request is a full compile: on the plugin it finds nothing, on the plugin
with a filter callback that does not take the filtered value it reports the
hand-written WPHX7117 error at the callback, and on the plugin with an entry
`Hook.filter()` the hand-written WPHX7062 error at that entry, as `wphx
check` does.

The `blocks` and `editor` lists are asked about in test/editor-entry, a
plugin with a dynamic block, a static block, three editor entries, a post
type and a taxonomy, in both of wphx's compiles of it:

- the server typing compile, with the markup package's signatures and the
  editor package as stand-ins (CompilerRunner.serverArguments): hover on a
  hook callback, on the callback of `PostTypes.saved(Product)`, on `Post`
  in a taxonomy's `postTypes` and on a block's render function, and
  completion after `Blocks.`. Hover on what only the editor compile types (blank space and
  `category: Widgets` inside a block's options, and an editor entry's view)
  answers with no item and no error: it reaches the checks that run after
  typing, and those of the stand-ins and the markup package must not report
  code that a display request typed as written;
- the two editor compiles, with test-editor-entry.py's arguments, which are
  PluginEditorBuild.compile's: in the block script's, hover on a block's
  edit view and on its `category`, which only the block's own type resolves,
  and the definition of that category, and, with `wordpress-hx-ide`, the
  diagnostics of a view whose template names the plugin's blocks
  (shop.NestedSite), which find no problem; in the editor extensions
  script's, hover on a sidebar's view;
- entries whose first argument is being typed before their options are
  written, as an editor shows them with the closing parenthesis it adds:
  completion in `Blocks.dynamicBlock(Ban)`, `Blocks.staticBlock(No)` and a
  static block's `deprecations: [Blocks.deprecated(No)]` lists the imported
  types in the server compile and in the block script's compile;
  completion in `Editor.sidebar(Panel.)` lists the view's class members in
  the editor extensions script's compile, and answers with no result and no
  error in the server compile, which does not type an editor entry. Haxe
  refused the first three before the macro ran while the options were a
  required argument, and the block script's compile refused the
  deprecation; the server compile did not type a deprecation at all. A
  hover on the static block's edit view while the dynamic block has no
  options, or while its own deprecation has no options, and on the
  sidebar's view while `Editor.store()` has no arguments, answers in the
  editor compiles.

In shop.ControlsSite, a hover on `Hidden` in a meta panel's `controls` finds
the `PanelControl` constant in the server compile and in the editor
extensions script's compile, and a hover on a control finds the component
with its `MetaControl<Int>` in the editor extensions script's compile, and
nothing in the server compile, which types no control.

Values that can be null are errors in the editor too, each once, with the
words and the fix of `wphx check`: in server code (NOTES) and in a view of the
editor package (VIEWS). A function with another error, such as a test for null
that is being written, shows only that error. These requests are about a
saved file, as the extension's are. The hooks plugin's configuration and the
compile server below answer the same.

With the wphx entry as its argument (packages/cli/build/wphx.js, or the
build in scripts/scaffold/test-production.sh), it also asks about the hooks
plugin through only the editor configuration that wphx writes
(IdeConfiguration): `wphx new plugin display-probe` with test/display-requests'
sources in place of the new plugin's, and `.wphx/runtime/ide/server.hxml`
as the only argument before `--display`, in the project root. The new
project's `.vscode/settings.json` must be the hand-written one below, and
its editor and markup configurations, whose packages have no module yet,
must include the server configuration. Every hooks request above must give
the same answer, less the usages request without wphx's init macro, which
the configuration always has. The configuration defines
`wordpress-hx-ide`, so the WPHX7117 error comes back as a diagnostic of
the JSON-RPC answer instead of a failed compile.

Then the same configuration is asked through one Haxe compile server, which
the VS Code Haxe extension keeps: diagnostics find nothing, then the
WPHX7117 error of a mistake that is only in the request (not on disk), a
hover after it, nothing again, completion after `Hook.`, and completion
after `CoreHooks.` within the bound. Without `wordpress-hx-ide`, Haxe 4.3.7
answers that diagnostics request through a compile server with no output
at all. Last, the server gets the `initialize` request that the extension
(vshaxe 2.34.1) sends when it starts one: completion items then come without
their documentation, at most 1,000 of them, filtered by what is typed, and
the editor asks for one item's documentation when it shows the item. So
completion after `CoreHooks.theC` must list `theContent` within the bound,
and resolving that item must give the summary of its WordPress docblock in
at most RESOLVED_ITEM_BOUND bytes. If completion after `CoreHooks.` does not
answer in time, the server is still busy with it, and these requests are not
asked.

scripts/examples/test-first-vertical-build.py asks Recipe Cards through each
of its three configurations after `wphx build`, with `Requests` from here.
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from types import ModuleType
from typing import Callable

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
sys.path.insert(0, str(REPOSITORY / "scripts/lib"))
from parallel_checks import run_checks  # noqa: E402

API = PACKAGE / "project-api"
# The class paths of the compile-time API: its own modules, and the reader of closed sets, which wphx packages from packages/build.
API_PATHS = ("-cp", str(API), "-cp", str(PACKAGE.parent / "build/src"))
GUTENBERG = REPOSITORY / "packages/gutenberg"
ROOT = PACKAGE / "test/display-requests"
SITE_PATH = "src/display/probe/Site.hx"
SITE = ROOT / SITE_PATH
SOURCE = SITE.read_text(encoding="utf-8")
WORDPRESS = API / "wordpresshx/WordPress.hx"
CORE_HOOKS = API / "wordpresshx/CoreHooks.hx"
SHOP = PACKAGE / "test/editor-entry"
SHOP_SITE = SHOP / "src/shop/Site.hx"
SHOP_SOURCE = SHOP_SITE.read_text(encoding="utf-8")
BLOCK_CATEGORY = GUTENBERG / "src/wordpress/hx/gutenberg/block/BlockCategory.hx"
# The blocks and the sidebar of test/editor-entry's Site.hx, as written there.
DYNAMIC_BLOCK = """Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.render
			})"""
STATIC_BLOCK = """Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: BannerEditor.editNote,
				save: NoteViews.save
			})"""
SIDEBAR = 'Editor.sidebar(Panel.render, {title: "Shop panel", postTypes: [Post, Product, Coupon]})'
# Each entry as an editor shows it while its first argument is being typed: the closing parenthesis that the editor
# adds, and no options yet.
TYPED_DYNAMIC_BLOCK = "Blocks.dynamicBlock(Ban)"
TYPED_STATIC_BLOCK = "Blocks.staticBlock(No)"
TYPED_SIDEBAR = "Editor.sidebar(Panel.)"
# The static block with an earlier saved form whose attributes class is being typed, before its options are written.
TYPED_DEPRECATION = "Blocks.deprecated(No)"
WITH_TYPED_DEPRECATION = STATIC_BLOCK.replace("save: NoteViews.save\n", "save: NoteViews.save,\n\t\t\t\tdeprecations: [" + TYPED_DEPRECATION + "]\n")
WIDGETS = 'var Widgets = "widgets";'

# The entries of the hooks list and the other declarations, as written in Site.hx.
ENTRY_2 = "Hook.filter(Hooks.theTitle, filterTitle)"
ENTRY_3 = "Hook.filter(Hooks.theTitle, Titles.bracket, Priority.Late)"
ENTRY_4 = "Hook.filter(CoreHooks.theContent, Titles.bracket, Priority.of(5))"
ENTRY_5 = "Hook.action(orderPaid, Titles.notePaid, Priority.Late)"
ROUTE = 'Rest.get("/titles/{id}", UserCan(EditPosts), Titles.show)'
SETTINGS = "sanitize: {suffix: Titles.cleanSuffix}"
ACTIVATE = "onActivate: Titles.activate"
# An admin page still being written: the plugin has no markup package, and a display request checks no function.
ADMIN_PAGE = "AdminPage.of(Titles.bracket, {capability: EditOthersPosts, load: Titles.show, actions: [Titles.cleanSuffix]})"
NOTICE = "AdminNotice.of(Titles.missingSuffix, {type: Warning, capability: ManageOptions, screens: [Dashboard, TitleSettings]})"

# `Hook.filter`'s declaration in WordPress.hx, as Haxe shows a macro's signature: the type parameter of each
# `ExprOf` argument, and `haxe.macro.Expr` as its result.
FILTER_SIGNATURE = (
    "(?hook:Null<wordpresshx.FilterHook<haxe.Function>>, ?callback:Null<haxe.Function>, ?priority:Null<wordpresshx.Priority>)"
    " -> haxe.macro.Expr"
)

# Public static members of Hook, Hooks and Blocks in WordPress.hx; `contracts` is the macro that lists Hooks' contracts.
HOOK_MEMBERS = {"action", "filter", "declareAction", "declareFilter"}
HOOKS_MEMBERS = {"init", "theTitle", "restApiInit", "adminMenu", "adminInit", "contracts"}
BLOCKS_MEMBERS = {"dynamicBlock", "staticBlock", "deprecated"}

# Fields of CoreHooks, picked by hand from WordPress 7.0 core hooks: the_content, save_post, excerpt_length and
# wp_head, and two reviewed hooks of Hooks. The lists that the macro reads are private and `@:noCompletion`.
CORE_HOOKS_SAMPLE = {"theContent", "savePost", "excerptLength", "wpHead", "theTitle", "init"}
CORE_HOOKS_HIDDEN = {"refusedFilters", "overriddenFilters", "filtersWithoutContract", "actionsWithoutContract", "dynamicHooks", "separatedHooks"}
# Seconds that completion after `CoreHooks.` may take. It took 1 to 2 s at a load average of 34 to 44 on a 12-core Mac;
# the bound only has to tell that from no answer on a slow CI runner.
CORE_HOOKS_BOUND = 60.0
# Bytes that one resolved item of that completion may take as JSON. It is about 4 KB; while CoreHooks was a class,
# each one held the whole class, 1.9 MB.
RESOLVED_ITEM_BOUND = 65536
# The summary of the_content's docblock in WordPress 7.0, wp-includes/post-template.php.
THE_CONTENT_SUMMARY = "Filters the post content."
# The `initialize` parameters of the VS Code Haxe extension (vshaxe 2.34.1) with its default settings, less `exclude`,
# the packages that toplevel completion leaves out.
EXTENSION_INITIALIZE = {"supportsResolve": True, "maxCompletionItems": 1000}

# PluginOptions in WordPress.hx, less `hooks`, `routes`, `settings`, `notices` and `onActivate`, which Site.hx sets.
OTHER_OPTIONS = {
    "name",
    "description",
    "version",
    "author",
    "license",
    "namespace",
    "updateUri",
    "restNamespace",
    "onDeactivate",
    "onUninstall",
    "keepDataOnUninstall",
    "postTypes",
    "taxonomies",
    "blocks",
    "editor",
    "externPhp",
    "adminPages",
}

# A filter callback that takes no parameters in place of filterTitle: PluginErrors.FilteredValueMissing.
MISTAKE = "Hook.filter(Hooks.theTitle, countInit)"
MISTAKE_MESSAGE = (
    "WPHX7117: `Hook.filter` callback `display.probe.Site.countInit` takes no parameters, but `the_title` passes the "
    "filtered value `title:String` first. Fix: Add `title:String` as the first parameter of `display.probe.Site.countInit`."
)
# A hooks entry with no arguments yet: PluginErrors.DeclarationWithoutArguments.
EMPTY_ENTRY = "Hook.filter()"
EMPTY_ENTRY_MESSAGE = (
    "WPHX7062: `Hook.filter` is called without arguments. Fix: Complete the call, such as "
    "`Hook.filter(Hooks.theTitle, Titles.decorate)`."
)
# Values that can be null: the author must see each in the editor, at the place and with the words and the fix of `wphx check`.
# `tested` tests its value, so it has no error.
NOTES_PATH = "src/display/probe/Notes.hx"
NOTES = """package display.probe;

@:structInit final class Notes {
	public final label:String = latest();

	public static function shout(title:Null<String>):String {
		return title.toUpperCase();
	}

	public static function tested(title:Null<String>):String {
		if (title == null) {
			return "";
		}
		return title.toUpperCase();
	}

	public static function dated(day:Null<String>):String {
		return "On " + day;
	}

	public static function longest(names:Null<Array<String>>):Int {
		var most = 0;
		for (name in names) {
			most = name.length > most ? name.length : most;
		}
		return most;
	}

	static function latest():Null<String> {
		return null;
	}
}
"""
NULL_FIELD = (
    'Null safety: Cannot access "toUpperCase" of a nullable value. Fix: The value before the dot can be null, as `Posts.find` gives for a post '
    "that is not there. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value?.field ?? other`."
)
NULL_IN_TEXT = (
    'Null safety: Cannot pass nullable value to not-nullable argument "value" of function "addToText". Fix: This value can be null, and the text '
    "would then hold the word `null`. Say what to write then, such as `\"On \" + (value ?? \"\")` or `'On ${value ?? \"\"}'`, or test it first, "
    "such as `if (value == null) return ...;`."
)
NULL_LIST = (
    "Fix: This text or list can be null; for a list, a loop, `map` and `filter` also read its `length` and its items. Test it first, such as "
    "`if (value == null) return ...;`, or say what to use then: `value?.length ?? 0`, or an empty list, such as `(items ?? []).map(...)` or "
    "`<for {item in items ?? []}>`."
)
NULL_INITIAL = (
    'Null safety: Cannot set nullable initial value for not-nullable field "label". Fix: This value can be null. Test it first, such as '
    "`if (value == null) return ...;`, or say what to use then: `value ?? other`."
)
NULL_PROP = (
    "Null safety: Cannot cast nullable value to not nullable type. Fix: This value can be null, and a type check `(value : Type)` takes no null; "
    "neither does a required prop, or a prop of an HTML element or a WordPress component. Say what to use then, such as `value ?? other` or "
    '`className={value ?? \"\"}`, or test it first, such as `if (value == null) return ...;` or `<if {value != null}>...</if>`.'
)
NOTES_ERRORS = {
    (4, "public final label:String = latest();", NULL_INITIAL),
    (7, "title.toUpperCase", NULL_FIELD),
    (18, "day", NULL_IN_TEXT),
    # Haxe finds a second error at this place, `Cannot access "length" of a nullable value`, with the same fix.
    (23, "<lines 23-25>", "Null safety: Cannot perform array access on nullable value. " + NULL_LIST),
}
# Code of `tested` that is being written: what replaces a text of NOTES, and the error that it has. Haxe
# leaves the code with the error out, and would then find a null in the correct last line, or in what it put in its place.
UNFINISHED = (
    ("an unknown name", "if (title == null) {", "if (titel == null) {", {(11, "titel", "Unknown identifier")}),
    ("a wrong return", 'return "";', 'return Titles.bracket("", 5);', {(12, "5", "Too many arguments")}),
    (
        "a test with an error",
        "if (title == null) {",
        "if (title == null || Titles.bracket(5) == title) {",
        {(11, "5", "Int should be String\nFor function argument 'title'")},
    ),
    ("an unknown method", 'return "";', "title = Titles.brackets();", {(12, "brackets", "Missing field")}),
    ("a class that is not written yet", 'return "";', "throw new Missing();", {(12, "Missing", "Unknown identifier")}),
    ("a value of a class that is not written yet", 'return "";', "title = new Missing();", {(12, "Missing", "Unknown identifier")}),
    ("a value of that class in a type check", 'return "";', "title = (new Missing() : String);", {(12, "Missing", "Unknown identifier")}),
    ("a wrong new value", 'return "";', "title = new String(1);", {(12, "1", "Int should be String\nFor function argument 'string'")}),
    ("a wrong argument of a new exception", 'return "";', "throw new haxe.Exception(1);", {(12, "1", "Int should be String\nFor function argument 'message'")}),
    (
        "a macro's error",
        "return title.toUpperCase();\n\t}\n\n\tpublic static function dated",
        'return wordpresshx.api.Posts.find(wordpresshx.api.Post, "x")?.title ?? title;\n\t}\n\n\tpublic static function dated',
        {(14, '"x"', 'WPHX7920: `Posts.find` is given a text, not an id. Fix: Write an id, or one key such as `{slug: "x"}`.')},
    ),
)
# Views of the editor package; `tag` tests its value.
VIEWS_PATH = "shop/editor/NullViews.hx"
VIEWS = """package shop.editor;

import wordpress.hx.gutenberg.browser.BrowserNode;

final class NullViews {
	public static function note(text:Null<String>):BrowserNode {
		return <p id={text}>{text}</p>;
	}

	public static function tag(text:Null<String>):BrowserNode {
		if (text == null) {
			return <></>;
		}
		return <p id={text}>{text.toUpperCase()}</p>;
	}
}
"""
VIEWS_ERRORS = {(7, "text", NULL_PROP)}
ERROR = re.compile(r"^(?P<path>[^:]+\.hx):(?P<line>\d+): characters (?P<start>\d+)-(?P<end>\d+) : (?P<message>.*)$")
Location = tuple[str, int, str]


def at(text: str, token: str, delta: int = 0, source: str = SOURCE) -> int:
    """The offset `delta` characters into `token` inside `text`, which occurs once in `source`."""
    if source.count(text) != 1 or text.count(token) != 1:
        raise SystemExit(f"the display fixture must hold {text!r} once, with {token!r} once in it")
    return source.index(text) + text.index(token) + delta


def typing_arguments(plan: Path, retype: bool = True) -> list[str]:
    """wphx's typing compile of the hooks plugin; without `retype`, the init macro that makes the macro interpreter load the API first."""
    return [
        *API_PATHS,
        "-D",
        "wordpress-hx-project-id=display-probe",
        "-D",
        "wordpress-hx-profile=wp70-release",
        "-D",
        "wordpress-hx-source-roots=src",
        "-D",
        f"wordpress-hx-plan-output={plan}",
        "-D",
        "wordpress-hx-entry-point=display.probe.Site",
        *(["--macro", "wordpresshx.WordPress.retypeProjectSources()"] if retype else []),
        "-D",
        "wordpress-hx-test-roots=test",
        "-cp",
        "src",
        "-cp",
        "test",
        "--macro",
        "include('display.probe', true, ['display.probe.editor'])",
        "-D",
        "wordpress-hx",
        "--no-output",
    ]


def shop_server_arguments(plan: Path, entry_point: str = "shop.Site") -> list[str]:
    """wphx's typing compile of test/editor-entry, with the markup and editor packages as CompilerRunner.serverArguments gives them."""
    return [
        *API_PATHS,
        "-D",
        "wordpress-hx-project-id=shop",
        "-D",
        "wordpress-hx-profile=wp70-release",
        "-D",
        "wordpress-hx-source-roots=src",
        "-D",
        f"wordpress-hx-plan-output={plan}",
        "-D",
        f"wordpress-hx-entry-point={entry_point}",
        "--macro",
        "wordpresshx.WordPress.retypeProjectSources()",
        "-cp",
        str(REPOSITORY / "packages/hxx/src"),
        "-D",
        "wordpress-hx-markup-package=shop.markup",
        "--macro",
        "wordpresshx.WordPress.markupLane()",
        "--macro",
        "wordpresshx.WordPress.stubPackage('shop.editor')",
        "-cp",
        "src",
        entry_point,
        "--no-output",
    ]


def shown(type_json: dict) -> str:
    """A type of Haxe's JSON display protocol as Haxe writes it, with each argument's name and the type's package."""
    kind = type_json["kind"]
    args = type_json.get("args")
    if kind == "TFun":
        parameters = ", ".join(("?" if item["opt"] else "") + item["name"] + ":" + shown(item["t"]) for item in args["args"])
        return f"({parameters}) -> {shown(args['ret'])}"
    if kind in ("TInst", "TAbstract", "TType", "TEnum"):
        path = args["path"]
        name = ".".join(path["pack"] + [path["typeName"]])
        params = args.get("params") or []
        return name + ("<" + ", ".join(shown(param) for param in params) + ">" if params else "")
    if kind == "TMono":
        return "Unknown"
    return kind


# Where a location's file is, as `covered` names it: the API first, which a generated project holds below its root.
LOCATIONS: list[tuple[Path, str]] = [(API, "<api>/"), (ROOT, ""), (SHOP, "<shop>/"), (GUTENBERG, "<gutenberg>/")]


def covered(file: str, span: dict) -> Location:
    """A JSON range as (path below a fixture, the API or packages/gutenberg, 1-based line, the text it covers)."""
    path = Path(file).resolve()
    start, end = span["start"], span["end"]
    if start["line"] != end["line"]:
        return str(path), start["line"] + 1, f"<lines {start['line'] + 1}-{end['line'] + 1}>"
    line = path.read_text(encoding="utf-8").splitlines()[start["line"]]
    for base, name in LOCATIONS:
        if path.is_relative_to(base):
            return name + path.relative_to(base).as_posix(), start["line"] + 1, line[start["character"] : end["character"]]
    return str(path), start["line"] + 1, line[start["character"] : end["character"]]


def line_of(path: Path, text: str) -> int:
    lines = path.read_text(encoding="utf-8").splitlines()
    matches = [number for number, line in enumerate(lines, 1) if text in line]
    if len(matches) != 1:
        raise SystemExit(f"{path.name} must hold {text!r} on one line")
    return matches[0]


class Compile:
    """One way of running Haxe on one plugin: its arguments before `--display`, its working directory, and the file asked about."""

    def __init__(self, haxe: str, arguments: Callable[[bool], list[str]], cwd: Path, file: Path) -> None:
        self.haxe = haxe
        self.arguments = arguments
        self.cwd = cwd
        self.file = file


class Requests:
    def __init__(self) -> None:
        self.failures: list[str] = []

    def run(self, compile: Compile, display: str, retype: bool = True, timeout: float = 600) -> subprocess.CompletedProcess[str]:
        """One request; past `timeout` seconds it raises subprocess.TimeoutExpired."""
        command = [compile.haxe, *compile.arguments(retype), "--display", display]
        # In its own process group, all of which a timeout stops: lix's `haxe` is a Node script that starts Haxe.
        process = subprocess.Popen(command, cwd=compile.cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, start_new_session=True)
        try:
            stdout, stderr = process.communicate(timeout=timeout)
        except BaseException:
            # A timeout, or Ctrl-C, which does not reach a process in its own session.
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.communicate()
            raise
        return subprocess.CompletedProcess(command, process.returncode, stdout, stderr)

    def rpc(
        self, compile: Compile, method: str, offset: int | None = None, contents: str | None = None, retype: bool = True, timeout: float = 600
    ) -> tuple[object, str]:
        """The result of one JSON-RPC request about the file asked about, or None and Haxe's output when the request failed."""
        params: dict[str, object] = {"file": str(compile.file)}
        if offset is not None:
            params["offset"] = offset
        if contents is not None:
            params["contents"] = contents
        if method in ("display/completion", "display/signatureHelp"):
            params["wasAutoTriggered"] = False
        return self.call(compile, method, params, retype, timeout)

    def call(self, compile: Compile, method: str, params: dict[str, object], retype: bool = True, timeout: float = 600) -> tuple[object, str]:
        """The result of one JSON-RPC request, or None and Haxe's output when the request failed."""
        result = self.run(compile, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}), retype, timeout)
        # Haxe writes the JSON-RPC answer on stderr.
        try:
            answer = json.loads(result.stderr)
        except json.JSONDecodeError:
            return None, (result.stdout + result.stderr).strip()
        if result.returncode != 0 or "result" not in answer:
            return None, (result.stdout + result.stderr).strip()
        return answer["result"]["result"], ""

    def expect(self, name: str, actual: object, expected: object, output: str) -> None:
        if output:
            self.failures.append(f"{name}: the request failed:\n  {output[:600]}")
            print(f"✗ {name}\n", end="")
        elif actual != expected:
            self.failures.append(f"{name}:\n  actual:   {actual!r}\n  expected: {expected!r}")
            print(f"✗ {name}\n", end="")
        else:
            # One write for each line, because groups of requests run at the same time.
            print(f"✓ {name}\n", end="")

    def hover(self, compile: Compile, name: str, offset: int, expected: tuple[str, str], contents: str | None = None) -> None:
        """A hover on a field or a local variable: its name and type."""
        result, output = self.rpc(compile, "display/hover", offset, contents)
        actual = None
        if result is not None:
            item = result["item"]
            args = item["args"] if isinstance(item.get("args"), dict) else {}
            field = args.get("field")
            if field is not None:
                actual = (field["name"], shown(field["type"]))
            elif item["kind"] == "Local":
                actual = (args["name"], shown(args["type"]))
            else:
                actual = (item["kind"], json.dumps(args)[:200])
        self.expect(name, actual, expected, output)

    def nothing(self, compile: Compile, name: str, offset: int, method: str = "display/hover", contents: str | None = None) -> None:
        """A hover or a completion that finds nothing at the cursor: Haxe answers with no result, and prints no error."""
        result, output = self.rpc(compile, method, offset, contents)
        self.expect(name, result, None, output)

    def completion(self, compile: Compile, name: str, offset: int, expected: set[str], contents: str | None = None) -> None:
        result, output = self.rpc(compile, "display/completion", offset, contents)
        actual = None if result is None else {item["args"]["field"]["name"] for item in result["items"] if item["kind"] == "ClassField"}
        self.expect(name, actual, expected, output)

    def types(self, compile: Compile, name: str, offset: int, expected: set[str], contents: str | None = None) -> None:
        """Toplevel completion, which lists every name in scope: the types it lists must include `expected`."""
        result, output = self.rpc(compile, "display/completion", offset, contents)
        actual = None
        if result is not None:
            listed = {item["args"]["path"]["typeName"] for item in result["items"] if item["kind"] == "Type"}
            actual = {"missing": sorted(expected - listed)}
        self.expect(name, actual, {"missing": []}, output)

    def core_completion(self, compile: Compile, name: str, offset: int) -> bool:
        """
        Completion after `CoreHooks.` within CORE_HOOKS_BOUND seconds: the hand-picked fields, and none of the hidden
        lists. False when it did not answer in time.
        """
        started = time.monotonic()
        try:
            result, output = self.rpc(compile, "display/completion", offset, timeout=CORE_HOOKS_BOUND)
        except subprocess.TimeoutExpired:
            self.failures.append(f"{name}: no answer within {CORE_HOOKS_BOUND:.0f} s")
            print(f"✗ {name}")
            return False
        names = None if result is None else {item["args"]["field"]["name"] for item in result["items"] if item["kind"] == "ClassField"}
        actual = None if names is None else {"missing": sorted(CORE_HOOKS_SAMPLE - names), "hidden": sorted(CORE_HOOKS_HIDDEN & names)}
        self.expect(f"{name} ({time.monotonic() - started:.1f} s)", actual, {"missing": [], "hidden": []}, output)
        return True

    def extension_completion(self, compile: Compile, name: str, offset: int, field: str, summary: str) -> None:
        """
        Completion after the extension's `initialize`, each request within CORE_HOOKS_BOUND seconds: it lists `field`,
        and resolving that item, as the editor does when it shows the item, gives documentation that starts with
        `summary`, in at most RESOLVED_ITEM_BOUND bytes.
        """
        started = time.monotonic()
        try:
            result, output = self.rpc(compile, "display/completion", offset, timeout=CORE_HOOKS_BOUND)
            items = [] if result is None else [item for item in result["items"] if item["kind"] == "ClassField" and item["args"]["field"]["name"] == field]
            resolved = None
            if items:
                resolved, output = self.call(compile, "display/completionItem/resolve", {"index": items[0]["index"]}, timeout=CORE_HOOKS_BOUND)
        except subprocess.TimeoutExpired:
            self.failures.append(f"{name}: no answer within {CORE_HOOKS_BOUND:.0f} s")
            print(f"✗ {name}")
            return
        documentation = None if not isinstance(resolved, dict) else resolved["item"]["args"]["field"]["doc"]
        actual = {
            "listed": bool(items),
            "documentation": None if documentation is None else documentation.strip().startswith(summary),
            "small": None if resolved is None else len(json.dumps(resolved)) <= RESOLVED_ITEM_BOUND,
        }
        self.expect(f"{name} ({time.monotonic() - started:.1f} s)", actual, {"listed": True, "documentation": True, "small": True}, output)

    def signature(self, compile: Compile, name: str, offset: int, expected: tuple[str, int], contents: str | None = None) -> None:
        result, output = self.rpc(compile, "display/signatureHelp", offset, contents)
        actual = None
        if result is not None:
            signature = result["signatures"][result["activeSignature"]]
            label = shown({"kind": "TFun", "args": {"args": signature["args"], "ret": signature["ret"]}})
            actual = (label, result["activeParameter"])
            if not signature.get("documentation", "").strip().startswith("Pass the value that WordPress filters"):
                actual = (label, result["activeParameter"], "no documentation")
        self.expect(name, actual, expected, output)

    def locations(self, compile: Compile, name: str, method: str, offset: int, expected: set[Location], retype: bool = True) -> None:
        result, output = self.rpc(compile, method, offset, retype=retype)
        actual = None if result is None else {covered(item["file"], item["range"]) for item in result}
        self.expect(name, actual, expected, output)

    def legacy_usages(self, compile: Compile, name: str, offset: int, expected: set[Location]) -> None:
        """Usages in the command-line form, which defines no `display`; Haxe writes `<pos>path:line: characters a-b</pos>`."""
        result = self.run(compile, f"{compile.file}@{offset}@usage")
        positions = re.findall(r"<pos>(.+?):(\d+): characters (\d+)-(\d+)</pos>", result.stderr)
        actual = None
        if positions or result.returncode == 0:
            actual = set()
            for file, line, start, end in positions:
                path = (compile.cwd / file).resolve()
                text = path.read_text(encoding="utf-8").splitlines()[int(line) - 1]
                actual.add((path.relative_to(compile.cwd.resolve()).as_posix(), int(line), text[int(start) - 1 : int(end) - 1]))
        self.expect(name, actual, expected, "" if actual is not None else (result.stdout + result.stderr).strip())

    def first_error(self, compile: Compile, contents: str) -> tuple[object, str]:
        """
        The first error that a diagnostics request on `contents` of the file asked about reports, as (path below the
        working directory, line, the text it covers, message), or None and what Haxe answered. Haxe 4.3.7 lists an
        error of its typer among the diagnostics, but answers an error that a macro raises, such as a WPHX error, as a
        failed compile; the VS Code Haxe extension shows either at its position.
        """
        result, output = self.rpc(compile, "display/diagnostics", contents=contents)
        lines = contents.splitlines()
        cwd = compile.cwd.resolve()
        if isinstance(result, list):
            for entry in result:
                for diagnostic in entry["diagnostics"]:
                    if diagnostic["severity"] == 1:
                        start, end = diagnostic["range"]["start"], diagnostic["range"]["end"]
                        text = lines[start["line"]][start["character"] : end["character"]]
                        return (Path(entry["file"]).resolve().relative_to(cwd).as_posix(), start["line"] + 1, text, diagnostic["args"]), ""
            return None, "no error among the diagnostics: " + json.dumps(result)[:600]
        first = ERROR.match(output.splitlines()[0]) if output else None
        if first is None:
            return None, output or "no error"
        line = int(first["line"])
        text = lines[line - 1][int(first["start"]) - 1 : int(first["end"]) - 1]
        return ((compile.cwd / first["path"]).resolve().relative_to(cwd).as_posix(), line, text, first["message"]), ""

    def errors(self, compile: Compile, name: str, contents: str, expected: set[tuple[int, str, str]]) -> None:
        """
        Every error that a diagnostics request reports once `contents` is saved in the file asked about, as (line, the
        text it covers, message). The VS Code Haxe extension asks when a file is opened or saved, without its contents.
        Haxe gives no words for a name that it does not know, and a list of fields for a missing one.
        """
        compile.file.write_text(contents, encoding="utf-8")
        result, output = self.rpc(compile, "display/diagnostics")
        actual = None
        if isinstance(result, list):
            words = {1: "Unknown identifier", 7: "Missing field"}
            found = [
                (*covered(entry["file"], item["range"])[1:], words.get(item["kind"], item["args"]))
                for entry in result
                for item in entry["diagnostics"]
                if item["severity"] == 1
            ]
            # For an unknown name in a class, Haxe also offers to add a field of that name.
            found = [item for item in found if item[2] != "Missing field" or (*item[:2], "Unknown identifier") not in found]
            actual = sorted(found)
        self.expect(name, actual, sorted(expected), output)

    def nulls(self, compile: Compile, prefix: str = "") -> None:
        """The errors of values that can be null; `compile` asks about Notes.hx, which this writes and removes."""
        self.errors(compile, prefix + "diagnostics: values that can be null", NOTES, NOTES_ERRORS)
        for name, text, unfinished, errors in UNFINISHED:
            if NOTES.count(text) != 1:
                raise SystemExit(f"NOTES must hold {text!r} once")
            self.errors(
                compile, prefix + f"diagnostics: {name} in a function that tests for null", NOTES.replace(text, unfinished), NOTES_ERRORS | errors
            )
        # Haxe counts places in the characters of a String, not in bytes. A byte order mark is one character.
        accents = NOTES.replace('return "";', 'return "ñandú — 🦤";').replace("\tpublic static", "\t/** Até já, 日本 🦤 */\n\tpublic static", 1)
        self.errors(
            compile,
            prefix + "diagnostics: values that can be null after accents and emoji",
            accents,
            {(line if line < 5 else line + 1, text, message) for line, text, message in NOTES_ERRORS if line != 23}
            | {(24, "<lines 24-26>", message) for line, _, message in NOTES_ERRORS if line == 23},
        )
        self.errors(compile, prefix + "diagnostics: values that can be null after a byte order mark", "\ufeff" + NOTES, NOTES_ERRORS)
        handled = "package display.probe;\n\nfinal class Notes {\n\tpublic static function dated(day:Null<String>):String {\n\t\treturn day ?? \"\";\n\t}\n}\n"
        self.errors(compile, prefix + "diagnostics: no value that can be null is left", handled, set())
        compile.file.unlink()

    def diagnostics(self, compile: Compile, prefix: str = "") -> None:
        result, output = self.rpc(compile, "display/diagnostics")
        self.expect(prefix + "diagnostics: the plugin has no problem", result, [], output)
        actual, output = self.first_error(compile, SOURCE.replace(ENTRY_2, MISTAKE))
        expected = (SITE_PATH, line_of(SITE, ENTRY_2), "countInit", MISTAKE_MESSAGE)
        self.expect(prefix + "diagnostics: a filter callback without the filtered value", actual, expected, output)
        actual, output = self.first_error(compile, SOURCE.replace(ENTRY_2, EMPTY_ENTRY))
        expected = (SITE_PATH, line_of(SITE, ENTRY_2), EMPTY_ENTRY, EMPTY_ENTRY_MESSAGE)
        self.expect(prefix + "diagnostics: an entry without arguments", actual, expected, output)


def load_editor_entry_test() -> ModuleType:
    """test-editor-entry.py, whose `arguments` are PluginEditorBuild.compile's and whose `lix_haxe` resolves packages/gutenberg's libraries."""
    spec = importlib.util.spec_from_file_location("editor_entry_test", PACKAGE / "scripts/test-editor-entry.py")
    if spec is None or spec.loader is None:
        raise SystemExit("test-editor-entry.py cannot be loaded")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> None:
    if len(sys.argv) > 2:
        raise SystemExit("usage: test-display-requests.py [<wphx entry, such as packages/cli/build/wphx.js>]")
    wphx = Path(sys.argv[1]).resolve() if len(sys.argv) == 2 else None
    version = subprocess.run(["haxe", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    if version != "4.3.7":
        raise SystemExit(f"the display request test requires Haxe 4.3.7, found {version}")
    requests = Requests()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-display-") as raw:
        # Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
        scratch = Path(raw).resolve()
        plan = scratch / "plugin-plan.json"
        probe = Compile("haxe", lambda retype: typing_arguments(plan, retype), ROOT, SITE)
        # The requests with a time limit run alone; the others run after them, in groups that share no file.
        check_core_hooks(requests, probe)
        groups = [
            lambda: check_hooks(requests, probe, plan),
            lambda: check_nulls(requests, scratch),
            lambda: check_view_nulls(requests, scratch),
            lambda: check_blocks(requests, scratch),
            lambda: check_meta_panel_controls(requests, scratch),
        ]
        project = None if wphx is None else generated_project(wphx, scratch / "generated")
        if project is not None:
            check_core_hooks(requests, generated_compile(project), GENERATED)
            groups.append(lambda: check_generated(requests, project))
        run_checks(groups)
        if project is not None:
            check_compile_server(requests, project)
    if requests.failures:
        raise SystemExit("display requests failed:\n" + "\n".join(requests.failures))
    print("WordPress.plugin display requests passed: hover, completion, signature help, definitions, usages and diagnostics")


def check_core_hooks(requests: Requests, probe: Compile, prefix: str = "") -> None:
    """The hooks plugin's request that has a time limit, so it must not run beside others."""
    requests.core_completion(probe, prefix + "completion: after `CoreHooks.` in the 4th entry", at(ENTRY_4, "theContent", 0))


def check_hooks(requests: Requests, probe: Compile, plan: Path, prefix: str = "") -> None:
    """The hooks plugin's requests; `plan` is where the compile writes the plugin plan, and `prefix` starts each check's name."""
    site_line = lambda text: line_of(SITE, text)  # noqa: E731
    filter_title = (SITE_PATH, site_line("public static function filterTitle"), "filterTitle")
    the_title = ("<api>/wordpresshx/WordPress.hx", line_of(WORDPRESS, "public static final theTitle:"), "theTitle")
    the_content = ("<api>/wordpresshx/CoreHooks.hx", line_of(CORE_HOOKS, "public static final theContent:"), "theContent")
    broken = SOURCE.replace(ENTRY_2, MISTAKE)
    empty = SOURCE.replace(ENTRY_2, EMPTY_ENTRY)
    admin = SOURCE.replace("\t\tnotices: [", f"\t\tadminPages: [{ADMIN_PAGE}],\n\t\tnotices: [")

    for name, offset, expected, contents in (
        (
            "the callback of the 2nd entry",
            at(ENTRY_2, "filterTitle", 3),
            ("filterTitle", "(title:String, postId:Int, settings:display.probe.TitleSettings) -> String"),
            None,
        ),
        ("the hook of the 2nd entry", at(ENTRY_2, "theTitle", 3), ("theTitle", "wordpresshx.FilterHook<(title:String, postId:Int) -> String>"), None),
        ("the callback of the 3rd entry", at(ENTRY_3, "bracket", 3), ("bracket", "(title:String) -> String"), None),
        ("a Priority constant in the 3rd entry", at(ENTRY_3, "Late", 2), ("Late", "wordpresshx.Priority"), None),
        ("the CoreHooks hook of the 4th entry", at(ENTRY_4, "theContent", 3), ("theContent", "wordpresshx.FilterHook<(content:String) -> String>"), None),
        ("the declared hook of the 5th entry", at(ENTRY_5, "orderPaid", 3), ("orderPaid", "wordpresshx.ActionHook<(orderId:Int) -> Void>"), None),
        ("the route handler", at(ROUTE, "show", 2), ("show", "(id:Int) -> display.probe.Shown"), None),
        ("the capability of the route's permission", at(ROUTE, "EditPosts", 3), ("EditPosts", "wordpresshx.Capability"), None),
        ("a sanitize method of the settings page", at(SETTINGS, "cleanSuffix", 3), ("cleanSuffix", "(value:String) -> String"), None),
        (
            "the message function of the admin notice",
            at(NOTICE, "missingSuffix", 3),
            ("missingSuffix", "(settings:display.probe.TitleSettings) -> String"),
            None,
        ),
        ("the type of the admin notice", at(NOTICE, "Warning", 3), ("Warning", "wordpresshx.NoticeType"), None),
        ("the capability of the admin notice", at(NOTICE, "ManageOptions", 3), ("ManageOptions", "wordpresshx.Capability"), None),
        ("a screen of WordPress in the admin notice", at(NOTICE, "Dashboard", 3), ("Dashboard", "wordpresshx.AdminScreen"), None),
        ("the body of an admin page", at(ADMIN_PAGE, "bracket", 3, admin), ("bracket", "(title:String) -> String"), admin),
        ("the capability of an admin page", at(ADMIN_PAGE, "EditOthersPosts", 3, admin), ("EditOthersPosts", "wordpresshx.Capability"), admin),
        ("the loader of an admin page", at(ADMIN_PAGE, "show", 2, admin), ("show", "(id:Int) -> display.probe.Shown"), admin),
        ("an action of an admin page", at(ADMIN_PAGE, "cleanSuffix", 3, admin), ("cleanSuffix", "(value:String) -> String"), admin),
        (
            "the 3rd entry after a callback that does not fit in the 2nd",
            at(ENTRY_3, "bracket", 3, broken),
            ("bracket", "(title:String) -> String"),
            broken,
        ),
        (
            "the 3rd entry after a 2nd entry without arguments",
            at(ENTRY_3, "bracket", 3, empty),
            ("bracket", "(title:String) -> String"),
            empty,
        ),
    ):
        requests.hover(probe, prefix + "hover: " + name, offset, expected, contents)

    requests.completion(probe, prefix + "completion: after `Hook.` in the 2nd entry", at(ENTRY_2, "filter(", 0), HOOK_MEMBERS)
    requests.completion(probe, prefix + "completion: after `Hooks.` in the 3rd entry, before its callback", at(ENTRY_3, "theTitle", 0), HOOKS_MEMBERS)
    typing = SOURCE.replace(ENTRY_3, "Hook.filter(Hooks.)")
    requests.completion(
        probe,
        prefix + "completion: after `Hooks.` in an entry being typed, without a callback yet",
        typing.index("Hook.filter(Hooks.)") + len("Hook.filter(Hooks."),
        HOOKS_MEMBERS,
        typing,
    )
    unset = SOURCE.replace("\t\tonActivate: Titles.activate\n", "\t\tonActivate: Titles.activate,\n\t\t\n")
    requests.completion(
        probe,
        prefix + "completion: the option names that WordPress.plugin does not set yet",
        unset.index("Titles.activate,\n") + len("Titles.activate,\n\t\t"),
        OTHER_OPTIONS,
        unset,
    )

    for name, options, cursor, expected in (
        ("the options of a route", "{}", 1, {"ability"}),
        (
            "the options that the ability of a route does not set yet",
            '{ability: {label: "Show", }}',
            len('{ability: {label: "Show", '),
            {"name", "description", "showInRest", "showInMcp", "destructive", "idempotent"},
        ),
    ):
        route = SOURCE.replace(ROUTE, ROUTE[:-1] + f", {options})")
        requests.completion(probe, prefix + "completion: " + name, route.index(ROUTE[:-1]) + len(ROUTE[:-1]) + 2 + cursor, expected, route)

    requests.signature(probe, prefix + "signature help: at the callback of the 2nd entry", at(ENTRY_2, "filterTitle", 0), (FILTER_SIGNATURE, 1))
    opened = SOURCE.replace(ENTRY_3, "Hook.filter()")
    requests.signature(
        probe,
        prefix + "signature help: right after `Hook.filter(` in an entry being typed",
        opened.index("Hook.filter()") + len("Hook.filter("),
        (FILTER_SIGNATURE, 0),
        opened,
    )

    requests.locations(probe, prefix + "definition: the callback of the 2nd entry", "display/definition", at(ENTRY_2, "filterTitle", 3), {filter_title})
    requests.locations(probe, prefix + "definition: the hook of the 3rd entry", "display/definition", at(ENTRY_3, "theTitle", 3), {the_title})
    requests.locations(probe, prefix + "definition: the CoreHooks hook of the 4th entry", "display/definition", at(ENTRY_4, "theContent", 3), {the_content})

    late = {(SITE_PATH, site_line(ENTRY_3), "Late"), (SITE_PATH, site_line(ENTRY_5), "Late")}
    bracket = {(SITE_PATH, site_line(ENTRY_3), "bracket"), (SITE_PATH, site_line(ENTRY_4), "bracket")}
    activate = {(SITE_PATH, site_line(ACTIVATE), "activate")}
    requests.locations(probe, prefix + "usages: Priority.Late", "display/references", at(ENTRY_3, "Late", 2), late)
    requests.locations(probe, prefix + "usages: Titles.bracket", "display/references", at(ENTRY_3, "bracket", 3), bracket)
    requests.locations(probe, prefix + "usages: the activation callback", "display/references", at(ACTIVATE, "activate", 3), activate)
    requests.legacy_usages(probe, prefix + "usages in the command-line form: Priority.Late", at(ENTRY_3, "Late", 2), late)
    if not prefix:
        # Only the hand-written arguments can leave out wphx's init macro.
        requests.locations(probe, "usages without wphx's init macro: Priority.Late", "display/references", at(ENTRY_3, "Late", 2), late, False)

    exists = plan.exists()
    requests.expect(prefix + "no display request writes the plugin plan", exists, False, "")
    requests.diagnostics(probe, prefix)


def check_nulls(requests: Requests, scratch: Path) -> None:
    """Values that can be null, in the typing compile of a copy of the hooks plugin, as the editor configuration gives it (`-D wordpress-hx-ide`)."""
    project = scratch / "nulls"
    shutil.copytree(ROOT, project)
    LOCATIONS.append((project, ""))
    ide = ["-D", "wordpress-hx-ide", "--macro", "wordpresshx.WordPress.requireNullSafety()"]
    requests.nulls(Compile("haxe", lambda retype: [*ide, *typing_arguments(scratch / "nulls-plan.json", retype)], project, project / NOTES_PATH))


def check_view_nulls(requests: Requests, scratch: Path) -> None:
    """The same in the block script's compile of a copy of test/editor-entry."""
    editor_entry = load_editor_entry_test()
    editor_entry.SOURCE = scratch / "nulls-shop"
    shutil.copytree(SHOP / "src", editor_entry.SOURCE)
    api = scratch / "nulls-api"
    shutil.copytree(API, api)
    output = scratch / "nulls-editor"
    (output / "tsx").mkdir(parents=True)
    (output / "metadata").mkdir()
    view = Compile(
        editor_entry.lix_haxe(),
        lambda retype: [*editor_entry.arguments("shop.Site", api, output, False), "-D", "wordpress-hx-ide"],
        GUTENBERG,
        editor_entry.SOURCE / VIEWS_PATH,
    )
    requests.errors(view, "editor compile: diagnostics: a prop that can be null", VIEWS, VIEWS_ERRORS)
    requests.errors(
        view,
        "editor compile: diagnostics: a prop that can be null after accents and emoji",
        VIEWS.replace("final class", "/** Até já, 日本 🦤 */ final class"),
        VIEWS_ERRORS,
    )
    requests.errors(
        view,
        "editor compile: diagnostics: an unknown name in a view that tests for null",
        VIEWS.replace("if (text == null) {", "if (txt == null) {"),
        VIEWS_ERRORS | {(11, "txt", "Unknown identifier")},
    )
    requests.errors(
        view,
        "editor compile: diagnostics: an unknown element in a view that tests for null",
        VIEWS.replace("return <></>;", "return <nope/>;"),
        VIEWS_ERRORS | {(12, "nope", "WPX3205: unknown browser HXX intrinsic <nope>.")},
    )


def check_meta_panel_controls(requests: Requests, scratch: Path) -> None:
    """`Editor.metaPanel`'s `controls` in shop.ControlsSite: `Hidden` in both compiles, a control in the editor's only."""
    site = SHOP / "src/shop/ControlsSite.hx"
    source = site.read_text(encoding="utf-8")
    controls = "controls: {place: ErrandControls.place, minutes: ErrandControls.minutes, archived: Hidden}"
    plan = scratch / "controls-plan.json"
    server = Compile("haxe", lambda retype: shop_server_arguments(plan, "shop.ControlsSite"), SHOP, site)
    editor_entry = load_editor_entry_test()
    api = scratch / "controls-api"
    shutil.copytree(API, api)
    output = scratch / "controls-extensions"
    (output / "tsx").mkdir(parents=True)
    (output / "metadata").mkdir()
    extensions = Compile(editor_entry.lix_haxe(), lambda retype: editor_entry.arguments("shop.ControlsSite", api, output, True), GUTENBERG, site)
    for compile, label in ((server, "server compile"), (extensions, "editor extensions compile")):
        requests.hover(compile, f"{label}: hover on `Hidden` in a meta panel's controls", at(controls, "Hidden", 2, source), ("Hidden", "wordpresshx.PanelControl"))
    requests.nothing(server, "server compile: hover on a meta panel's control", at(controls, "ErrandControls.minutes", 16, source))
    requests.hover(
        extensions,
        "editor extensions compile: hover on a meta panel's control",
        at(controls, "ErrandControls.minutes", 16, source),
        ("minutes", "(control:wordpress.hx.gutenberg.editor.MetaControl<Int>) -> wordpress.hx.gutenberg.browser.BrowserNode"),
    )
    exists = plan.exists()
    requests.expect("server compile: no display request about controls writes the plugin plan", exists, False, "")


def check_blocks(requests: Requests, scratch: Path) -> None:
    plan = scratch / "shop-plan.json"
    server = Compile("haxe", lambda retype: shop_server_arguments(plan), SHOP, SHOP_SITE)
    editor_entry = load_editor_entry_test()
    # The project API and the editor entry, where wphx materializes them for the editor compile.
    api = scratch / "api"
    shutil.copytree(API, api)
    output = scratch / "editor"
    (output / "tsx").mkdir(parents=True)
    (output / "metadata").mkdir()
    editor = Compile(editor_entry.lix_haxe(), lambda retype: editor_entry.arguments("shop.Site", api, output, False), GUTENBERG, SHOP_SITE)
    extensions_output = scratch / "extensions"
    (extensions_output / "tsx").mkdir(parents=True)
    (extensions_output / "metadata").mkdir()
    extensions = Compile(
        editor_entry.lix_haxe(), lambda retype: editor_entry.arguments("shop.Site", api, extensions_output, True), GUTENBERG, SHOP_SITE
    )

    requests.hover(
        server,
        "server compile: hover on the hook callback of a plugin with blocks and editor entries",
        at("Hook.action(Hooks.init, Orders.sync)", "sync", 2, SHOP_SOURCE),
        ("sync", "() -> Void"),
    )
    # The content declarations, typed in a display request as in a build: core's post type as the value of
    # wordpresshx.CorePostType, and the callback of a post type's save action with the post ID that the hook passes.
    requests.hover(
        server,
        "server compile: hover on core's post type in a taxonomy's post types",
        at("postTypes: [Product, Post]", "Post]", 2, SHOP_SOURCE),
        ("Post", "wordpresshx.CorePostType"),
    )
    requests.hover(
        server,
        "server compile: hover on the callback of a post type's save action",
        at("Hook.action(PostTypes.saved(Product), Orders.productSaved)", "productSaved", 2, SHOP_SOURCE),
        ("productSaved", "(postId:Int) -> Void"),
    )
    requests.hover(
        server,
        "server compile: hover on a dynamic block's render function",
        at("render: BannerView.render", ".render", 3, SHOP_SOURCE),
        ("render", "(banner:shop.Banner) -> wordpress.hx.hxx.ServerMarkup"),
    )
    requests.completion(
        server, "server compile: completion after `Blocks.`", at("Blocks.dynamicBlock(Banner", "dynamicBlock", 0, SHOP_SOURCE), BLOCKS_MEMBERS
    )
    requests.nothing(server, "server compile: hover on blank space in a block's options", at('\t\t\t\ttitle: "Banner"', "title", -1, SHOP_SOURCE))
    requests.nothing(server, "server compile: hover on a block's category", at("category: Widgets", "Widgets", 3, SHOP_SOURCE))
    requests.nothing(server, "server compile: hover on an editor entry's view", at("Editor.sidebar(Panel.render", "render", 2, SHOP_SOURCE))

    # A block entry whose first argument is being typed, before its options are written, in both compiles that type it.
    # In a compile of its own, as here, toplevel completion lists the types that Site.hx imports and those that the
    # compile has loaded: `Note`, which it imports from the editor package, and for `Ban` the imported `BannerEditor` and
    # `BannerView`, but not `shop.Banner`, which is in Site's own package and not loaded yet (also with the options
    # written). A compile server, as an editor keeps one, lists it too.
    for compile, label in ((server, "server compile"), (editor, "editor compile")):
        # (the entry as written, the entry as it is being typed, the call that holds the cursor, the text before it)
        for written, typed, call, typing, expected in (
            (DYNAMIC_BLOCK, TYPED_DYNAMIC_BLOCK, TYPED_DYNAMIC_BLOCK, "Blocks.dynamicBlock(Ban", {"BannerEditor", "BannerView"}),
            (STATIC_BLOCK, TYPED_STATIC_BLOCK, TYPED_STATIC_BLOCK, "Blocks.staticBlock(No", {"Note", "NoteViews"}),
            (STATIC_BLOCK, WITH_TYPED_DEPRECATION, TYPED_DEPRECATION, "Blocks.deprecated(No", {"Note", "NoteViews"}),
        ):
            contents = SHOP_SOURCE.replace(written, typed)
            requests.types(
                compile, f"{label}: completion in `{typing}` before the options are written", at(call, typing, len(typing), contents), expected, contents
            )
    # The same for a sidebar. The server compile does not type an editor entry's view, so it answers with no item.
    typing_sidebar = SHOP_SOURCE.replace(SIDEBAR, TYPED_SIDEBAR)
    requests.nothing(
        server,
        "server compile: completion in `Editor.sidebar(Panel.` before the options are written",
        at(TYPED_SIDEBAR, "Panel.", 6, typing_sidebar),
        "display/completion",
        typing_sidebar,
    )
    requests.completion(
        extensions,
        "editor extensions compile: completion in `Editor.sidebar(Panel.` before the options are written",
        at(TYPED_SIDEBAR, "Panel.", 6, typing_sidebar),
        {"render", "labelled"},
        typing_sidebar,
    )
    exists = plan.exists()
    requests.expect("server compile: no display request writes the plugin plan", exists, False, "")
    # An entry that is still being typed does not keep the editor compiles from answering about a later entry.
    unwritten = SHOP_SOURCE.replace(DYNAMIC_BLOCK, "Blocks.dynamicBlock(Banner)")
    requests.hover(
        editor,
        "editor compile: hover on the static block's edit view while the dynamic block before it has no options",
        at("edit: BannerEditor.editNote,", ".editNote", 3, unwritten),
        ("editNote", "(props:wordpress.hx.gutenberg.block.EditProps<shop.editor.Note>) -> wordpress.hx.gutenberg.browser.BrowserNode"),
        unwritten,
    )
    # A deprecation without options yet leaves the rest of its block typed through the Gutenberg builder.
    unwritten_deprecation = SHOP_SOURCE.replace(STATIC_BLOCK, WITH_TYPED_DEPRECATION.replace(TYPED_DEPRECATION, "Blocks.deprecated(Note)"))
    requests.hover(
        editor,
        "editor compile: hover on a static block's edit view while its deprecation has no options",
        at("edit: BannerEditor.editNote,", ".editNote", 3, unwritten_deprecation),
        ("editNote", "(props:wordpress.hx.gutenberg.block.EditProps<shop.editor.Note>) -> wordpress.hx.gutenberg.browser.BrowserNode"),
        unwritten_deprecation,
    )
    empty_store = SHOP_SOURCE.replace("Editor.store(Counter.store)", "Editor.store()")
    requests.hover(
        extensions,
        "editor extensions compile: hover on a sidebar's view while the store entry before it has no arguments",
        at("Editor.sidebar(Panel.render", "render", 2, empty_store),
        ("render", "() -> wordpress.hx.gutenberg.react.ReactNode"),
        empty_store,
    )

    category = "category: Widgets"
    requests.hover(
        editor,
        "editor compile: hover on a block's edit view",
        at("edit: BannerEditor.edit,", ".edit", 3, SHOP_SOURCE),
        ("edit", "(props:wordpress.hx.gutenberg.block.EditProps<shop.Banner>) -> wordpress.hx.gutenberg.browser.BrowserNode"),
    )
    requests.hover(
        editor, "editor compile: hover on a block's category", at(category, "Widgets", 3, SHOP_SOURCE), ("Widgets", "wordpress.hx.gutenberg.block.BlockCategory")
    )
    requests.hover(
        extensions,
        "editor extensions compile: hover on a sidebar's view",
        at("Editor.sidebar(Panel.render", "render", 2, SHOP_SOURCE),
        ("render", "() -> wordpress.hx.gutenberg.react.ReactNode"),
    )
    requests.locations(
        editor,
        "editor compile: definition of a block's category",
        "display/definition",
        at(category, "Widgets", 3, SHOP_SOURCE),
        # The value's name, as Haxe 4.3.7 answers without Genes. Genes 2.4.0's build macros lost the name's position, so
        # Haxe answered the whole declaration; genes-ts #311 (Genes 2.6.0) keeps it.
        {("<gutenberg>/src/wordpress/hx/gutenberg/block/BlockCategory.hx", line_of(BLOCK_CATEGORY, WIDGETS), "Widgets")},
    )

    # The editor's diagnostics of a view whose template names the plugin's blocks, in the block script's compile as the
    # editor configuration gives it (-D wordpress-hx-ide): Haxe types the file asked about before the entry point's
    # WordPress.plugin declares the blocks, so the block that the template names is resolved after typing, and the
    # diagnostics find no problem, as the build does.
    nested_output = scratch / "nested-editor"
    (nested_output / "tsx").mkdir(parents=True)
    (nested_output / "metadata").mkdir()
    nested = Compile(
        editor_entry.lix_haxe(),
        lambda retype: [*editor_entry.arguments("shop.NestedSite", api, nested_output, False), "-D", "wordpress-hx-ide"],
        GUTENBERG,
        SHOP / "src/shop/editor/ShelfViews.hx",
    )
    result, output = requests.rpc(nested, "display/diagnostics")
    requests.expect("editor compile: diagnostics of a view whose template names the plugin's blocks", result, [], output)


# The VS Code Haxe extension's settings that `wphx new plugin display-probe` writes, by hand: one configuration for
# each of wphx's compiles, where the extension takes the first whose `files` matches the file in the editor;
# diagnostics only for that file, and no completion cache build, a compile that is not a display request.
GENERATED_SETTINGS = {
    "haxe.configurations": [
        {"label": "wphx editor", "args": [".wphx/runtime/ide/editor.hxml"], "files": ["src/display/probe/editor/**/*.hx"]},
        {"label": "wphx markup", "args": [".wphx/runtime/ide/markup.hxml"], "files": ["src/display/probe/markup/**/*.hx"]},
        {"label": "wphx server", "args": [".wphx/runtime/ide/server.hxml"], "files": ["**/*.hx"]},
    ],
    "haxe.diagnosticsForAllOpenFiles": False,
    "haxe.buildCompletionCache": False,
}
SERVER_HXML = ".wphx/runtime/ide/server.hxml"


def generated_project(wphx: Path, scratch: Path) -> Path:
    """`wphx new plugin display-probe`, with the hooks plugin's sources in place of the new plugin's."""
    scratch.mkdir()
    created = subprocess.run(
        ["node", str(wphx), "new", "plugin", "display-probe", "--project", str(scratch)], capture_output=True, text=True, timeout=600
    )
    if created.returncode != 0:
        raise SystemExit("wphx new plugin display-probe failed:\n" + created.stdout + created.stderr)
    project = scratch / "display-probe"
    shutil.copytree(ROOT / "src", project / "src", dirs_exist_ok=True)
    shutil.copytree(ROOT / "test", project / "test", dirs_exist_ok=True)
    # The new project's API, where its configuration puts it, and the project, named as the fixture's are.
    LOCATIONS[:0] = [(project / ".wphx/runtime/ide/api", "<api>/"), (project, "")]
    return project


GENERATED = "generated configuration: "


def generated_compile(project: Path) -> Compile:
    return Compile("haxe", lambda retype: [SERVER_HXML], project, project / SITE_PATH)


def check_generated(requests: Requests, project: Path) -> None:
    """The hooks plugin's requests through only the configuration that wphx wrote for the new project."""
    prefix = GENERATED
    settings = json.loads((project / ".vscode/settings.json").read_text(encoding="utf-8"))
    requests.expect(prefix + ".vscode/settings.json", settings, GENERATED_SETTINGS, "")
    for lane in ("editor", "markup"):
        # The new plugin's package of that compile has no Haxe module yet, so its configuration is the server's.
        last = (project / f".wphx/runtime/ide/{lane}.hxml").read_text(encoding="utf-8").splitlines()[-1]
        requests.expect(prefix + f"{lane}.hxml includes server.hxml while its package has no module", last, SERVER_HXML, "")
    check_hooks(requests, generated_compile(project), project / ".wphx/runtime/ide/plugin-plan.json", prefix)
    requests.nulls(Compile("haxe", lambda retype: [SERVER_HXML], project, project / NOTES_PATH), prefix)


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def check_compile_server(requests: Requests, project: Path) -> None:
    """
    The generated configuration through one Haxe compile server, which the VS Code Haxe extension keeps: requests
    after a diagnostics request on an unsaved mistake must see the file as it is on disk again.
    """
    prefix = "compile server: "
    port = free_port()
    server = subprocess.Popen(["haxe", "--wait", str(port)], cwd=project, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(300):
            ready = subprocess.run(["haxe", "--connect", str(port), "-version"], capture_output=True, text=True, cwd=project)
            if ready.returncode == 0 and re.fullmatch(r"\d+\.\d+\.\d+", (ready.stdout + ready.stderr).strip()):
                break
            time.sleep(0.1)
        else:
            raise SystemExit("the Haxe compile server did not start")
        compile = Compile("haxe", lambda retype: ["--connect", str(port), SERVER_HXML], project, project / SITE_PATH)
        requests.diagnostics(compile, prefix)
        requests.nulls(Compile("haxe", compile.arguments, project, project / NOTES_PATH), prefix)
        requests.hover(compile, prefix + "hover after the mistake", at(ENTRY_3, "bracket", 3), ("bracket", "(title:String) -> String"))
        result, output = requests.rpc(compile, "display/diagnostics")
        requests.expect(prefix + "diagnostics: nothing again once the mistake is not in the editor", result, [], output)
        requests.completion(compile, prefix + "completion after `Hook.`", at(ENTRY_2, "filter(", 0), HOOK_MEMBERS)
        if not requests.core_completion(compile, prefix + "completion after `CoreHooks.`", at(ENTRY_4, "theContent", 0)):
            # The server still works on the request that its client gave up on, and would not answer the next one.
            requests.failures.append(prefix + "the extension's requests: not asked, the server is still busy")
            return
        # Last: the server keeps the setting for every later request, as the extension's server does.
        try:
            result, output = requests.call(compile, "initialize", EXTENSION_INITIALIZE, timeout=CORE_HOOKS_BOUND)
        except subprocess.TimeoutExpired:
            result, output = None, f"no answer within {CORE_HOOKS_BOUND:.0f} s"
        requests.expect(prefix + "the extension's initialize", isinstance(result, dict) and "methods" in result, True, output)
        requests.extension_completion(
            compile,
            prefix + "after the extension's initialize: completion after `CoreHooks.theC`, and the documentation of `theContent`",
            at(ENTRY_4, "theContent", 4),
            "theContent",
            THE_CONTENT_SUMMARY,
        )
    finally:
        server.terminate()
        server.wait(timeout=30)


if __name__ == "__main__":
    main()
    sys.exit(0)
