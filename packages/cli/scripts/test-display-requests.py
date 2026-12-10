#!/usr/bin/env python3
"""Ask Haxe about the hooks list of WordPress.plugin as an editor does.

An editor learns about Haxe code from display requests: the Haxe language
server of VS Code sends each one to Haxe as JSON-RPC, the argument of
`--display`, such as `{"method": "display/hover", "params": {"file": ...,
"offset": ...}}`. Haxe answers while it types the code at the cursor; a
request whose compile fails answers with the error instead. Here each
request runs in its own Haxe process.

The plugin is test/display-requests, laid out as `wphx new plugin` lays out
a project (`src/<package>/Site.hx` and `test/`), with a hooks list of five
entries, a route, a settings page and an activation callback. Each request
is compiled with the arguments of wphx's own typing compile: those that
CompilerRunner.typePlugin passes (PluginMacroRuntime.compilerArguments,
with the project API from its source tree) and the lines of the scaffold's
`.wphx/bootstrap/project.hxml` (ScaffoldProjection.hxml).

Every request must answer, and its answer must be the hand-written one
below:

- hover on the hook and the callback of entries after the first, on a
  `Priority` constant, on the route handler and on the settings class;
- completion after `Hook.`, after `Hooks.` in the hook of an entry whose
  callback follows, in an entry being typed that has no callback yet, and
  of the option names of `WordPress.plugin`;
- signature help inside `Hook.filter(`, in a written entry and in one being
  typed;
- go-to-definition of a callback and of a hook field;
- the usages of a `Priority` constant and of a callback, asked in JSON-RPC
  and in the command-line form `file@offset@usage`, in which Haxe defines no
  `display`, and once without wphx's init macro
  (`WordPress.retypeProjectSources`), as a hand-written editor configuration
  may leave it out: a usages request then types the API's macro modules
  without inlining, and the macro interpreter sets their statics in the
  order they are declared (PluginPlanRules.MAX_POST_TYPE).

No display request may write the plugin plan. The editor's diagnostics
request is a full compile: on the plugin it finds nothing, and on the
plugin with a filter callback that does not take the filtered value it
reports the hand-written WPHX7117 error at the callback, as `wphx check`
does.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
API = PACKAGE / "project-api"
ROOT = PACKAGE / "test/display-requests"
SITE_PATH = "src/display/probe/Site.hx"
SITE = ROOT / SITE_PATH
WORDPRESS = API / "wordpresshx/WordPress.hx"
SOURCE = SITE.read_text(encoding="utf-8")

# The entries of the hooks list, as written in Site.hx.
ENTRY_2 = "Hook.filter(Hooks.theTitle, filterTitle)"
ENTRY_3 = "Hook.filter(Hooks.theTitle, Titles.bracket, Priority.Late)"
ENTRY_4 = "Hook.filter(CoreHooks.theContent, Titles.bracket, Priority.of(5))"
ENTRY_5 = "Hook.action(orderPaid, Titles.notePaid, Priority.Late)"
ROUTE = 'Rest.get("/titles/{id}", UserCan(EditPosts), Titles.show)'
SETTINGS = "sanitize: {suffix: Titles.cleanSuffix}"

# `Hook.filter`'s declaration in WordPress.hx, as Haxe shows a macro's signature: the type parameter of each
# `ExprOf` argument, and `haxe.macro.Expr` as its result.
FILTER_SIGNATURE = (
    "(hook:wordpresshx.FilterHook<haxe.Function>, ?callback:Null<haxe.Function>, ?priority:Null<wordpresshx.Priority>)"
    " -> haxe.macro.Expr"
)

# Public static members of Hook and Hooks in WordPress.hx; `contracts` is the macro that lists Hooks' contracts.
HOOK_MEMBERS = {"action", "filter", "declareAction", "declareFilter"}
HOOKS_MEMBERS = {"init", "theTitle", "restApiInit", "adminMenu", "adminInit", "contracts"}

# PluginOptions in WordPress.hx, less `hooks`, `routes`, `settings` and `onActivate`, which Site.hx sets.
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
    "blocks",
    "editor",
}

# A filter callback that takes no parameters in place of filterTitle: PluginErrors.FilteredValueMissing.
MISTAKE = "Hook.filter(Hooks.theTitle, countInit)"
MISTAKE_MESSAGE = (
    "WPHX7117: `Hook.filter` callback `display.probe.Site.countInit` takes no parameters, but `the_title` passes the "
    "filtered value `title:String` first. Fix: Add `title:String` as the first parameter of `display.probe.Site.countInit`."
)
ERROR = re.compile(r"^(?P<path>[^:]+\.hx):(?P<line>\d+): characters (?P<start>\d+)-(?P<end>\d+) : (?P<message>.*)$")


def at(text: str, token: str, delta: int = 0, source: str = SOURCE) -> int:
    """The offset `delta` characters into `token` inside `text`, which occurs once in `source`."""
    if source.count(text) != 1 or text.count(token) != 1:
        raise SystemExit(f"the display fixture must hold {text!r} once, with {token!r} once in it")
    return source.index(text) + text.index(token) + delta


def arguments(plan: Path, retype: bool = True) -> list[str]:
    """wphx's typing compile; without `retype`, the init macro that makes the macro interpreter load the API first."""
    return [
        "-cp",
        str(API),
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


def covered(file: str, span: dict) -> tuple[str, int, str]:
    """A JSON range as (path below the fixture or the API, 1-based line, the text it covers)."""
    path = Path(file).resolve()
    start, end = span["start"], span["end"]
    if start["line"] != end["line"]:
        raise SystemExit(f"a range of more than one line: {file} {span}")
    line = path.read_text(encoding="utf-8").splitlines()[start["line"]]
    for base, name in ((ROOT, ""), (API, "<api>/")):
        if path.is_relative_to(base):
            return name + path.relative_to(base).as_posix(), start["line"] + 1, line[start["character"] : end["character"]]
    raise SystemExit(f"a range in another file: {file}")


def line_of(path: Path, text: str) -> int:
    lines = path.read_text(encoding="utf-8").splitlines()
    matches = [number for number, line in enumerate(lines, 1) if text in line]
    if len(matches) != 1:
        raise SystemExit(f"{path.name} must hold {text!r} on one line")
    return matches[0]


class Requests:
    def __init__(self, scratch: Path) -> None:
        self.plan = scratch / "plugin-plan.json"
        self.failures: list[str] = []

    def run(self, display: str, retype: bool = True) -> subprocess.CompletedProcess[str]:
        command = ["haxe", *arguments(self.plan, retype), "--display", display]
        return subprocess.run(command, capture_output=True, text=True, cwd=ROOT, timeout=600)

    def rpc(self, method: str, offset: int | None = None, contents: str | None = None, retype: bool = True) -> tuple[object, str]:
        """The result of one JSON-RPC request, or None and Haxe's output when the request failed."""
        params: dict[str, object] = {"file": str(SITE)}
        if offset is not None:
            params["offset"] = offset
        if contents is not None:
            params["contents"] = contents
        if method in ("display/completion", "display/signatureHelp"):
            params["wasAutoTriggered"] = False
        result = self.run(json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}), retype)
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
            print(f"✗ {name}")
        elif actual != expected:
            self.failures.append(f"{name}:\n  actual:   {actual!r}\n  expected: {expected!r}")
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")

    def hover(self, name: str, offset: int, expected: tuple[str, str]) -> None:
        result, output = self.rpc("display/hover", offset)
        actual = None
        if result is not None:
            item = result["item"]
            field = item["args"].get("field") if item["kind"] == "ClassField" else None
            actual = (field["name"], shown(field["type"])) if field is not None else (item["kind"], json.dumps(item["args"])[:200])
        self.expect(name, actual, expected, output)

    def completion(self, name: str, offset: int, expected: set[str], contents: str | None = None) -> None:
        result, output = self.rpc("display/completion", offset, contents)
        actual = None if result is None else {item["args"]["field"]["name"] for item in result["items"] if item["kind"] == "ClassField"}
        self.expect(name, actual, expected, output)

    def signature(self, name: str, offset: int, expected: tuple[str, int], contents: str | None = None) -> None:
        result, output = self.rpc("display/signatureHelp", offset, contents)
        actual = None
        if result is not None:
            signature = result["signatures"][result["activeSignature"]]
            label = shown({"kind": "TFun", "args": {"args": signature["args"], "ret": signature["ret"]}})
            actual = (label, result["activeParameter"])
            if not signature.get("documentation", "").strip().startswith("Pass the value that WordPress filters"):
                actual = (label, result["activeParameter"], "no documentation")
        self.expect(name, actual, expected, output)

    def locations(self, name: str, method: str, offset: int, expected: set[tuple[str, int, str]], retype: bool = True) -> None:
        result, output = self.rpc(method, offset, retype=retype)
        actual = None if result is None else {covered(item["file"], item["range"]) for item in result}
        self.expect(name, actual, expected, output)

    def legacy_usages(self, name: str, offset: int, expected: set[tuple[str, int, str]]) -> None:
        """Usages in the command-line form, which defines no `display`; Haxe writes `<pos>path:line: characters a-b</pos>`."""
        result = self.run(f"{SITE}@{offset}@usage")
        positions = re.findall(r"<pos>(.+?):(\d+): characters (\d+)-(\d+)</pos>", result.stderr)
        actual = None
        if positions or result.returncode == 0:
            actual = set()
            for file, line, start, end in positions:
                text = Path(file).resolve().read_text(encoding="utf-8").splitlines()[int(line) - 1]
                actual.add((Path(file).resolve().relative_to(ROOT).as_posix(), int(line), text[int(start) - 1 : int(end) - 1]))
        self.expect(name, actual, expected, "" if actual is not None else (result.stdout + result.stderr).strip())

    def diagnostics(self) -> None:
        result, output = self.rpc("display/diagnostics")
        self.expect("diagnostics: the plugin has no problem", result, [], output)
        broken = SOURCE.replace(ENTRY_2, MISTAKE)
        result, output = self.rpc("display/diagnostics", contents=broken)
        line = line_of(SITE, ENTRY_2)
        first = ERROR.match(output.splitlines()[0]) if result is None and output else None
        actual = None
        if first is not None:
            text = broken.splitlines()[int(first["line"]) - 1][int(first["start"]) - 1 : int(first["end"]) - 1]
            actual = (first["path"], int(first["line"]), text, first["message"])
        expected = (SITE_PATH, line, "countInit", MISTAKE_MESSAGE)
        self.expect("diagnostics: a filter callback without the filtered value", actual, expected, "" if actual else output or repr(result))


def main() -> None:
    version = subprocess.run(["haxe", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    if version != "4.3.7":
        raise SystemExit(f"the display request test requires Haxe 4.3.7, found {version}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-display-") as raw:
        requests = Requests(Path(raw))
        check(requests)
    if requests.failures:
        raise SystemExit("display requests failed:\n" + "\n".join(requests.failures))
    print("WordPress.plugin display requests passed: hover, completion, signature help, definitions, usages and diagnostics")


def check(requests: Requests) -> None:
    site_line = lambda text: line_of(SITE, text)  # noqa: E731
    filter_title = (SITE_PATH, site_line("public static function filterTitle"), "filterTitle")
    the_title = ("<api>/wordpresshx/WordPress.hx", line_of(WORDPRESS, "public static final theTitle:"), "theTitle")

    requests.hover(
        "hover: the callback of the 2nd entry",
        at(ENTRY_2, "filterTitle", 3),
        ("filterTitle", "(title:String, postId:Int, settings:display.probe.TitleSettings) -> String"),
    )
    requests.hover(
        "hover: the hook of the 2nd entry",
        at(ENTRY_2, "theTitle", 3),
        ("theTitle", "wordpresshx.FilterHook<(title:String, postId:Int) -> String>"),
    )
    requests.hover("hover: the callback of the 3rd entry", at(ENTRY_3, "bracket", 3), ("bracket", "(title:String) -> String"))
    requests.hover("hover: a Priority constant in the 3rd entry", at(ENTRY_3, "Late", 2), ("Late", "wordpresshx.Priority"))
    requests.hover(
        "hover: the CoreHooks hook of the 4th entry",
        at(ENTRY_4, "theContent", 3),
        ("theContent", "wordpresshx.FilterHook<(content:String) -> String>"),
    )
    requests.hover(
        "hover: the declared hook of the 5th entry",
        at(ENTRY_5, "orderPaid", 3),
        ("orderPaid", "wordpresshx.ActionHook<(orderId:Int) -> Void>"),
    )
    requests.hover("hover: the route handler", at(ROUTE, "show", 2), ("show", "(id:Int) -> display.probe.Shown"))
    requests.hover("hover: a sanitize method of the settings page", at(SETTINGS, "cleanSuffix", 3), ("cleanSuffix", "(value:String) -> String"))

    requests.completion("completion: after `Hook.` in the 2nd entry", at(ENTRY_2, "filter(", 0), HOOK_MEMBERS)
    requests.completion("completion: after `Hooks.` in the 3rd entry, before its callback", at(ENTRY_3, "theTitle", 0), HOOKS_MEMBERS)
    typing = SOURCE.replace(ENTRY_3, "Hook.filter(Hooks.)")
    requests.completion(
        "completion: after `Hooks.` in an entry being typed, without a callback yet",
        typing.index("Hook.filter(Hooks.)") + len("Hook.filter(Hooks."),
        HOOKS_MEMBERS,
        typing,
    )
    unset = SOURCE.replace("\t\tonActivate: Titles.activate\n", "\t\tonActivate: Titles.activate,\n\t\t\n")
    requests.completion(
        "completion: the option names that WordPress.plugin does not set yet",
        unset.index("Titles.activate,\n") + len("Titles.activate,\n\t\t"),
        OTHER_OPTIONS,
        unset,
    )

    requests.signature("signature help: at the callback of the 2nd entry", at(ENTRY_2, "filterTitle", 0), (FILTER_SIGNATURE, 1))
    opened = SOURCE.replace(ENTRY_3, "Hook.filter()")
    requests.signature(
        "signature help: right after `Hook.filter(` in an entry being typed",
        opened.index("Hook.filter()") + len("Hook.filter("),
        (FILTER_SIGNATURE, 0),
        opened,
    )

    requests.locations("definition: the callback of the 2nd entry", "display/definition", at(ENTRY_2, "filterTitle", 3), {filter_title})
    requests.locations("definition: the hook of the 3rd entry", "display/definition", at(ENTRY_3, "theTitle", 3), {the_title})

    late = {(SITE_PATH, site_line(ENTRY_3), "Late"), (SITE_PATH, site_line(ENTRY_5), "Late")}
    bracket = {(SITE_PATH, site_line(ENTRY_3), "bracket"), (SITE_PATH, site_line(ENTRY_4), "bracket")}
    requests.locations("usages: Priority.Late", "display/references", at(ENTRY_3, "Late", 2), late)
    requests.locations("usages: Titles.bracket", "display/references", at(ENTRY_3, "bracket", 3), bracket)
    requests.legacy_usages("usages in the command-line form: Priority.Late", at(ENTRY_3, "Late", 2), late)
    # A usages request types the API's macros without inlining when it reaches them before anything else
    # does, as a hand-written editor configuration without wphx's init macro lets it.
    requests.locations("usages without wphx's init macro: Priority.Late", "display/references", at(ENTRY_3, "Late", 2), late, False)

    exists = requests.plan.exists()
    requests.expect("no display request writes the plugin plan", exists, False, "")
    requests.diagnostics()


if __name__ == "__main__":
    main()
    sys.exit(0)
