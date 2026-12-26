#!/usr/bin/env python3
"""Check `Rest.use` and `Rest.call`, with which Haxe editor code calls the plugin's own REST routes.

The plugin is packages/cli/test/rest-calls: a block that loads a recipe and
renames it. `check` builds it once with `wphx build` and checks, with every
expected value written by hand:

- the script's dependencies, and that it holds none of the handlers' code;
- that each mistake in the block's view is a positioned compile error;
- what an editor completes in a call;
- that a call in the view script, which runs on the public pages, is refused.

test-editor-examples.py calls it, and then uses the block in WordPress 7.0's
editor (rest-calls-playwright.mjs). To run it alone, without WordPress:

usage: test-rest-calls.py <packages/cli/build/wphx.js>
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "scripts/scaffold"), str(ROOT / "packages/cli/scripts")]
plugin_production = import_module("test-plugin-production")
editor_entry = import_module("test-editor-entry")
display_requests = import_module("test-display-requests")

FIXTURE = ROOT / "packages/cli/test/rest-calls"
SLUG = "recipe-desk"
VIEW = "src/recipe/desk/editor/RecipeLinkViews.hx"
DEPENDENCIES = "'react-jsx-runtime', 'wp-api-fetch', 'wp-block-editor', 'wp-blocks', 'wp-components', 'wp-element'"

# The routes by handler, as wphx writes them for the editor compile: the project's editor configuration has none.
ROUTES = """recipe.desk.Recipes.find\tGET /recipes/{id}
recipe.desk.Recipes.rename\tPOST /recipes/{id}
recipe.desk.Recipes.note\tGET /notes/{name}
recipe.desk.Recipes.secret\tGET /secret
recipe.desk.Recipes.newest\tGET /newest
recipe.desk.Recipes.newest\tGET /latest
"""

UNUSED = (
    "WPHX7250: The answer of a `Rest.call` is not used here, so a failure would pass unseen. "
    "Fix: Add `.then(answered, failed)`, with one function for the answer and one for the error."
)

# A mistake: the text of the view that it replaces, the text in its place, the text at which Haxe must report it, and the message.
MISTAKES: dict[str, tuple[str, str, str, str]] = {
    "a value of another type": ("null : {id: id}", 'null : {id: "7"}', '"7"', "String should be Int"),
    "a missing value": ("null : {id: id}", "null : {}", "{}", "Object requires field id"),
    "no values": ("find, id == 0 ? null : {id: id}", "find", "Rest.use", "Object requires field id"),
    "an unknown value": (
        "null : {id: id}",
        "null : {id: id, lagn: 1}",
        "1}",
        "WPHX7247: `Rest.use` handler `recipe.desk.Recipes.find` takes no `lagn`. Fix: Rename `lagn` to `lang`, or remove it.",
    ),
    "a value for a route that takes none": (
        "Recipes.secret)",
        "Recipes.secret, {id: 1})",
        "1}",
        "WPHX7248: `Rest.call` handler `recipe.desk.Recipes.secret` takes no `id`: its route takes no values. "
        "Fix: Remove `id`, or give the handler a parameter for it.",
    ),
    "a text for an enum": ("null : {id: id}", 'null : {id: id, detail: "full"}', '"full"', "String should be Null<recipe.desk.Detail>"),
    "a field that the answer does not have": ("${recipe.title}", "${recipe.name}", "name}", "Null<recipe.desk.Recipe> has no field name"),
    "the 404 left out": (
        """			case Loaded(null): <p className="recipe">No such recipe</p>;\n""",
        "",
        "recipe.id",
        """Null safety: Cannot access "id" of a nullable value. Fix: The value before the dot can be null, as `Posts.find` gives for a post """
        "that is not there. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value?.field ?? other`.",
    ),
    "the failure left out": (
        """			case Failed(error): <p className="recipe">{'Failed: ${error.message}'}</p>;\n""",
        "",
        "Rest.use(Recipes.find, id",
        "Unmatched patterns: Failed",
    ),
    "`then` without the failure": (
        """, error -> '${error.kind}: ${error.message}'""",
        "",
        "Rest.call(Recipes.note",
        "Not enough arguments, expected failed:wordpress.hx.gutenberg.rest.RestError -> String",
    ),
    "a method that serves no route": (
        "Recipes.secret",
        "Recipes.count",
        "Recipes.count",
        "WPHX7245: `Rest.call` handler `recipe.desk.Recipes.count` serves no route of the plugin. Fix: Add a route for "
        "`recipe.desk.Recipes.count` to `routes` of `WordPress.plugin`, or name the handler of a route.",
    ),
    "a handler of two routes": (
        "Recipes.secret",
        "Recipes.newest",
        "Recipes.newest",
        "WPHX7246: `Rest.call` handler `recipe.desk.Recipes.newest` serves `GET /newest` and `GET /latest`, so the call does not say "
        "which one it means. Fix: Give the route that this code calls a handler of its own, which may call `recipe.desk.Recipes.newest`.",
    ),
    "a method that is not there": ("Recipes.secret", "Recipes.nothing", "nothing", "Class<recipe.desk.Recipes> has no field nothing"),
    "the route's name in place of the handler": (
        "Recipes.secret",
        '"GET /secret"',
        '"GET /secret"',
        """WPHX7251: `Rest.call` is given `"GET /secret"`, which is not the name of a route's handler. Fix: Pass the method that """
        "the route names, such as `Recipes.find`, by its name.",
    ),
    "an empty call": (
        "Recipes.secret",
        "",
        "Rest.call()",
        "WPHX7062: `Rest.call` is called without arguments. Fix: Complete the call, such as `Rest.call(Recipes.find, {id: 7})`.",
    ),
    "a record of another type": ("{id:Int, lang:String}", "{id:String, lang:String}", "asked.value", "String should be Int"),
    "a record with an unknown field": (
        "{id:Int, lang:String}",
        "{id:Int, lagn:String}",
        "asked.value",
        "WPHX7247: `Rest.use` handler `recipe.desk.Recipes.find` takes no `lagn`. Fix: Rename `lagn` to `lang`, or remove it.",
    ),
    "values that are no record": (
        "find, asked.value",
        "find, id",
        "id)",
        "WPHX7249: `Rest.use` handler `recipe.desk.Recipes.find` is given `id` for its values, which is not a record. "
        "Fix: Write the values as a record, such as `{id: ..., detail: ..., lang: ...}`.",
    ),
    "null for the values of `Rest.call`": (
        "note, {name: title.value}",
        "note, null",
        "null",
        "WPHX7249: `Rest.call` handler `recipe.desk.Recipes.note` is given `null` for its values, which is not a record. "
        "Fix: Write the values as a record, such as `{name: ...}`.",
    ),
    "`Rest.call` without `then`": (
        'outcome.set("Saving");',
        'Rest.call(Recipes.secret);\n\t\t\toutcome.set("Saving");',
        "Rest.call(Recipes.secret)",
        UNUSED,
    ),
    "`Rest.call` without `then` through a function": (
        """final read = () -> {
			Rest.call(Recipes.note, {name: title.value}).then(note -> note.text, error -> '${error.kind}: ${error.message}').then(text -> outcome.set(text));
		};""",
        "final read = () -> Rest.call(Recipes.note, {name: title.value});",
        "read()",
        UNUSED,
    ),
    "a variable that holds the handler": (
        "final open = () -> {\n\t\t\tRest.call(Recipes.secret)",
        "final secret = Recipes.secret;\n\t\tfinal open = () -> {\n\t\t\tRest.call(secret)",
        "secret)",
        "WPHX7251: `Rest.call` is given `secret`, which is not the name of a route's handler. Fix: Pass the method that the route names, "
        "such as `Recipes.find`, by its name.",
    ),
    "a route declaration in a view": (
        "Rest.call(Recipes.secret)",
        'Rest.get("/secret", Public, Recipes.secret)',
        "Rest.get",
        "WPHX7252: `Rest.get` declares a route, but this code runs in the browser. Fix: Call a route by its handler: "
        "`Rest.use(Recipes.find, {id: 7})` in a component to read, or `Rest.call` in an event handler.",
    ),
}


def build(cli: Path, scratch: Path) -> Path:
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    scratch.mkdir(parents=True)
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(scratch)])
    project = scratch / SLUG
    shutil.copytree(FIXTURE / "src", project / "src", dirs_exist_ok=True)
    runtime.command(project, "build")
    return project


def check_script(project: Path) -> None:
    editor = project / "build/wordpress" / SLUG / "editor"
    asset = (editor / "editor.asset.php").read_text()
    assert f"'dependencies' => array({DEPENDENCIES})" in asset, asset
    script = (editor / "editor.js").read_text()
    assert "/recipe-desk/v1/recipes/{id}" in script
    # `server-only` is in the handlers' texts, `find-recipe` names an ability; the others are what the handlers' PHP calls.
    for text in ("server-only", "not renamed", "find-recipe", "wp_update_post", "get_post"):
        assert text not in script, text


def check_view_script(cli: Path, project: Path) -> None:
    """A route call that the view script reaches stops the build; the calls of its class that only the editor reaches do not."""
    assert "/recipe-desk/" not in (project / "build/wordpress" / SLUG / "view/view.js").read_text()
    view = project / VIEW
    source = view.read_text()
    before = "start():Void {\n"
    assert source.count(before) == 1
    view.write_text(source.replace(before, before + "\t\tRest.call(Recipes.secret).then(_ -> {}, _ -> {});\n"))
    line = source[: source.index(before)].count("\n") + 2
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    events = runtime.command(project, "build", expected=5)
    view.write_text(source)
    failure = next(event["payload"]["diagnostic"] for event in events if event.get("event") == "diagnostic")
    assert failure["code"] == "WPHX3504", failure
    assert failure["message"] == (
        f"{VIEW}:{line}: characters 3-28 : this `Rest` call is in the view script, which runs on the public pages, "
        "but `Rest.use` and `Rest.call` are for the editor"
    ), failure


def check_crash(cli: Path, project: Path) -> None:
    """Haxe 4.3.7 crashes at a `throw` that is a value in an object, without a position: the fix names the function."""
    handlers = project / "src/recipe/desk/Recipes.hx"
    source = handlers.read_text()
    assert source.count('titles: [for (post in Posts.list(Post, {perPage: 3})) post.title].join(", "),') == 1
    handlers.write_text(source.replace('[for (post in Posts.list(Post, {perPage: 3})) post.title].join(", ")', '(throw "later" : String)'))
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    events = runtime.command(project, "build", expected=5)
    handlers.write_text(source)
    failure = next(event["payload"]["diagnostic"] for event in events if event.get("event") == "diagnostic")
    assert failure["remediations"] == [
        "Haxe's compiler crashed in `recipe.desk.Recipes.shelf`. It does so at a `throw` that is a value in an object with another "
        'value after it, such as `{minutes: throw "later", servings: 2}`: write the `throw` before the object.'
    ], failure
    # Haxe writes notes about the crash: not into the SDK or the project.
    assert not (ROOT / "packages/gutenberg/dump").exists() and not (project / "dump").exists()


def check_mistakes(project: Path, scratch: Path) -> None:
    routes = scratch / "routes.txt"
    routes.write_text(ROUTES)
    view = project / VIEW
    source = view.read_text()
    # The static block writes its plan to a file that must be absent.
    plan = scratch / "static-block-plan.json"
    haxe = editor_entry.lix_haxe()
    with editor_entry.compile_server(haxe) as port:

        def compile(text: str) -> list[str]:
            view.write_text(text)
            plan.unlink(missing_ok=True)
            command = [haxe, "--connect", str(port), ".wphx/runtime/ide/editor.hxml", "-D", f"wordpress-hx-editor-routes={routes}"]
            command += ["-D", f"wordpress_hx_static_block_plan={plan}"]
            result = subprocess.run(command, cwd=project, text=True, capture_output=True, check=False)
            lines = [line for line in result.stderr.splitlines() if " : Warning : " not in line]
            assert (result.returncode == 0) == (lines == []), result
            return lines

        assert (lines := compile(source)) == [], lines
        failures: list[str] = []
        for name, (before, after, at, message) in MISTAKES.items():
            assert source.count(before) == 1, name
            text = source.replace(before, after)
            lines = compile(text)
            # In the changed line or below it, else above it.
            start = text.find(at, source.rindex("\n", 0, source.index(before)))
            start = text.index(at) if start < 0 else start
            line, column = text.count("\n", 0, start) + 1, start - text.rfind("\n", 0, start)
            found = re.fullmatch(r"(.+):(\d+): (?:characters (\d+)-\d+|lines \d+-\d+) : (.*)", lines[0]) if lines else None
            expected = (VIEW, str(line), str(column), message)
            if found is None or found.groups() != expected:
                failures.append(f"{name}:\n  expected {expected}\n  " + "\n  ".join(lines))
        view.write_text(source)
    assert not failures, "\n".join(failures)


def check_completion(project: Path) -> None:
    view = project / VIEW
    source = view.read_text()
    requests = display_requests.Requests()
    editor = display_requests.Compile("haxe", lambda retype: [".wphx/runtime/ide/editor.hxml"], project, view)
    # The text of the view, and what stands in its place while the author writes; the cursor is at `|`.
    for name, before, after, expected in (
        ("the values of Rest.use", "null : {id: id}", "null : {|}", {"id", "detail", "lang"}),
        ("the values of Rest.call that are not there yet", "{id: id, title: title.value}", "{id: id, |}", {"title", "note"}),
        ("a value in the call", "title: title.value}", "title: title.|value}", {"set", "update", "value"}),
        ("the answer of Rest.call", "Recipes.secret).then(note -> outcome.set(note.text)", "Recipes.secret).then(note -> outcome.set(note.|text)", {"text"}),
    ):
        assert source.count(before) == 1, name
        written = source.replace(before, after)
        requests.completion(editor, name, written.index("|"), expected, written.replace("|", "", 1))
    assert not requests.failures, "\n".join(requests.failures)


def check(cli: Path, scratch: Path) -> Path:
    """Every check above; return the plugin's ZIP."""
    # Haxe names files by the resolved path; macOS reaches temporary directories through a link.
    project = build(cli, scratch.resolve() / "project")
    check_script(project)
    check_mistakes(project, scratch)
    check_completion(project)
    check_view_script(cli, project)
    check_crash(cli, project)
    return project / "dist" / f"{SLUG}.zip"


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-rest-calls.py <packages/cli/build/wphx.js>")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-rest-calls-") as raw:
        check(Path(sys.argv[1]).resolve(), Path(raw))
    print("rest calls check passed")


if __name__ == "__main__":
    main()
