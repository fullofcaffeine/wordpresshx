#!/usr/bin/env python3
"""Check that a plugin's editor compile on a warm Haxe compile server writes what a cold compile writes.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-warm-editor.py [--dev] [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. When no
`browser-sdk` sits next to it (scripts/scaffold/expose-browser-sdk.sh), the
test exposes the SDK in a private copy of the runtime. CI runs both modes,
each as its own step, in the editor-dev lane of the haxe job.

wphx builds a plugin's editor scripts with Genes: one Haxe compile of the
packaged `wordpresshx.EditorEntry` and the project's sources for the block
script, and one for the editor extensions script (PluginEditorBuild). wphx
dev sends these compiles to its `haxe --wait` server. A compile server reuses
the typed module of a file
whose modification time, in whole seconds, has not changed, and does not run
that module's macros again; between requests with the same arguments it keeps
the macro interpreter and resets only the static variables that have an
initializer. The macros of the editor compile, WordPress.plugin in editor
mode, the block builder that writes the block plan and each `block.json`, the
editor entry plan and the browser HXX lowering, must still write in every
request what a compile without a server writes.

For each example below the test:

1. copies the example's committed files and runs `wphx build` once, with a
   `haxe` of its own first on PATH. For the editor compile, that `haxe`
   records the arguments and working directory, copies the compile-time API
   that wphx wrote for it and the directories wphx made, and fails, which ends
   the build; it passes every other call to the Lix shim;
2. replays that compile with wphx's private directory for the build replaced
   by one fixed directory, as one compile server session would keep it, so
   that the API and every output path stay the same from request to request;
3. edits the source step by step. After each step it runs the compile through
   one `haxe --wait` server and then without a server, with the same
   arguments, files and directories, and requires the two outputs (the TSX,
   the block plan, each block.json, the editor plan) to be the same bytes
   (`diff -r`). A step whose source does not compile must fail in both with
   the same error lines.

The steps, in order:

- examples/first-vertical (two dynamic blocks, a markup package that the
  editor compile sees as stubs): 1. the first request; 2. the same source
  again. A server that reused the entry point's module would not run
  WordPress.plugin and the block builder, and would write no block plan and
  no block.json; 3. a text in a block view; 4. another text in that view,
  after which the test sets the file's modification time back: an edit within
  the same second; 5. a block's title in the entry point; 6. a default of an
  attributes class, a module outside the editor package; 7. a type error in a
  block view, then 8. its fix; 9. values that can be null in that view (in a
  text, a list, a component prop and a text field), 10. the same source again, 11. an edit of
  another module while they are there, and 12. their fix;
- examples/editor-sidebar (one sidebar): 1. the first request; 2. the
  sidebar's title in the editor entry; 3. a text in the sidebar view, within
  the same second; 4. an editor entry that names a missing function, then 5.
  its fix;
- examples/todo-data-store-lab (a store, an onLoad function and a sidebar):
  1. the first request; 2. the initial state in the domain module, which the
  editor package reaches through imports; 3. the onLoad entry removed.

Each example has one editor script. Expected outputs are not written by
hand: the oracle is the cold compile of the same source. The script prints,
for each step, how long the warm and the cold compile took.

With `--dev`, the test runs `wphx dev --services=none` itself on a copy of
examples/first-vertical, with test-warm-server.py's `haxe` on PATH (it logs
the server with -v and records every call), and edits it step by step. After
each step it builds the same source with a cold `wphx build` in a new copy of
the project made before any build (only the PHP quality receipt comes along),
and requires the published plugin folder and the ZIP to be the same bytes
(`diff -r`, `cmp`), leaving out what test-warm-server.py leaves out (the PHP
quality gate's report and manifest entries, which wphx dev writes after
publishing, and after an unchanged step the record of the inputs); a step
that does not compile must fail in both with the same messages, and wphx dev
must keep its plugin. In every step each editor
compile must be a compile-server request (the Lix shim with `--connect`),
one for each script the plugin has, that reuses cached modules and types
again only the project's modules and `EditorEntry`, except a script whose
defines are new to the server. The steps: an asset added, so no Haxe file
changes; a comment and a text in a block view; another text within the same
second; a block's title in the entry point; the text of line comments that
the test put in both packages' import.hx, an attributes class and the entry
point before the first build, files without markup or type parameters, which
wphx dev must not compile at all (no typing, no request, the detail
`comments-only`); the text of line comments in a block view and a markup
function, files with markup, which stand for their bytes, so wphx dev must
compile them (it publishes nothing new); in one save, the text after `//` inside the markup of a
markup function and of a block view, which is markup text, not a comment,
so it must compile and publish; a block view that imports the text of a
Haxe module into its markup through a `@:markup` string whose escapes spell
`import` (tink_hxx's `{import "file"}`; the markup parser reads the string's
value), then a comment in that module, which the markup holds, so it must
compile and publish (these three steps check the new text in the published
files instead of building cold); a sidebar added, so the plugin
gets its editor extensions script; the sidebar's title; a text in the sidebar
view within the same second; a type error in a block view, then its fix; the
compile server stopped, then a comment, after which wphx dev must start
exactly one new server. The script prints each step's time and the server's
memory (its footprint on macOS, its resident size elsewhere).
"""

from __future__ import annotations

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
from dataclasses import dataclass, field
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
EDITOR_MAIN = "wordpresshx.EditorEntry"


@dataclass
class Edit:
    path: str
    old: str
    new: str


@dataclass
class Step:
    name: str
    edits: list[Edit] = field(default_factory=list)
    same_second: bool = False
    fails: bool = False
    # How many error lines a step that fails has, when that matters.
    errors: int | None = None


@dataclass
class Example:
    directory: str
    steps: list[Step]


CARD_EDITOR = "src/recipe/cards/editor/CardEditor.hx"
CARD = "src/recipe/cards/Card.hx"
RECIPE_SITE = "src/recipe/cards/Site.hx"
SIDEBAR_SITE = "src/todo/readiness/Site.hx"
LAB_SITE = "src/todo/lab/Site.hx"

VIEW_START = "final id = props.attributes.recipe;"
# Haxe finds the last error directly. For the others it checks a copy of the function (NullCopies).
NULLS = """
\t\tfinal words = wordpress.hx.gutenberg.react.Hooks.useState((null : Null<Array<String>>));
\t\tfinal label = "a" + props.className;
\t\tfinal long = words.value.map(word -> word.length);
\t\tfinal options:ButtonProps = {className: props.className};
\t\tfinal name:String = props.className;"""
NULLS_HANDLED = """
\t\tfinal words = wordpress.hx.gutenberg.react.Hooks.useState((null : Null<Array<String>>));
\t\tfinal label = "a" + (props.className ?? "");
\t\tif (words.value != null) words.value.map(word -> word.length);
\t\tfinal options:ButtonProps = {className: props.className ?? ""};"""

EXAMPLES = [
    Example(
        "examples/first-vertical",
        [
            Step("first request"),
            Step("the same source again"),
            Step("a text in a block view", [Edit(CARD_EDITOR, 'tr("Choose a recipe")', 'tr("Choose one recipe")')]),
            Step(
                "another text in the block view, within the same second",
                [Edit(CARD_EDITOR, 'tr("Loading the recipes.")', 'tr("Loading every recipe")')],
                same_second=True,
            ),
            Step("a block's title in the entry point", [Edit(RECIPE_SITE, 'title: "Recipe card",', 'title: "Recipe card, warm",')]),
            Step(
                "a default in the attributes class",
                [Edit(CARD, "public final recipe = 0;", "public final recipe = 1;")],
            ),
            Step(
                "a type error in a block view",
                [Edit(CARD_EDITOR, "value={'$id'}", "value={id}")],
                fails=True,
            ),
            Step("its fix", [Edit(CARD_EDITOR, "value={id}", "value={'$id'}")]),
            Step("values that can be null in a block view", [Edit(CARD_EDITOR, VIEW_START, VIEW_START + NULLS)], fails=True, errors=4),
            Step("the same nulls again", fails=True, errors=4),
            Step(
                "another module while the nulls are there",
                [Edit(CARD, "public final recipe = 1;", "public final recipe = 2;")],
                fails=True,
                errors=4,
            ),
            Step("the fix of the nulls", [Edit(CARD_EDITOR, NULLS, NULLS_HANDLED)]),
            Step("the same source without nulls again"),
        ],
    ),
    Example(
        "examples/editor-sidebar",
        [
            Step("first request"),
            Step("the sidebar's title in the editor entry", [Edit(SIDEBAR_SITE, 'title: "Todo Studio readiness",', 'title: "Todo Studio runway",')]),
            Step(
                "a text in the sidebar view, within the same second",
                [Edit("src/todo/readiness/editor/Runway.hx", 'tr("Before this ships")', 'tr("Before this goes out")')],
                same_second=True,
            ),
            Step(
                "an editor entry that names a missing function",
                [Edit(SIDEBAR_SITE, "Editor.sidebar(Runway.render,", "Editor.sidebar(Runway.missing,")],
                fails=True,
            ),
            Step("its fix", [Edit(SIDEBAR_SITE, "Editor.sidebar(Runway.missing,", "Editor.sidebar(Runway.render,")]),
        ],
    ),
    Example(
        "examples/todo-data-store-lab",
        [
            Step("first request"),
            Step(
                "the initial state in the domain module",
                [Edit("src/todo/lab/TodoDomain.hx", 'title: "Shape the project brief"', 'title: "Shape the brief"')],
            ),
            Step("the onLoad entry removed", [Edit(LAB_SITE, "Editor.onLoad(TodoStore.watch),", "")]),
        ],
    ),
]

# The `haxe` that wphx finds first on PATH: it records the editor compile and fails it, and runs every other call.
RECORDING_HAXE = r"""#!/usr/bin/env python3
import json, os, shutil, sys
from pathlib import Path

arguments = sys.argv[1:]
if "-main" in arguments and arguments[arguments.index("-main") + 1] == os.environ["WARM_EDITOR_MAIN"]:
    api = next(Path(value) for value in arguments if value.endswith("/api") and (Path(value) / "wordpresshx/EditorEntry.hx").is_file())
    root = api.parent
    capture = Path(os.environ["WARM_EDITOR_CAPTURE"])
    shutil.copytree(api, capture / "api")
    # What the compile reads beside the API: the routes that editor code can call.
    (capture / "files").mkdir()
    for path in root.iterdir():
        if path.is_file():
            shutil.copyfile(path, capture / "files" / path.name)
    directories = sorted(
        path.relative_to(root).as_posix() for path in root.rglob("*") if path.is_dir() and not path.is_relative_to(api)
    )
    (capture / "compile.json").write_text(
        json.dumps({"cwd": os.getcwd(), "arguments": arguments, "root": str(root), "directories": directories}), encoding="utf-8"
    )
    print("the warm editor test recorded this compile and stops the build here", file=sys.stderr)
    sys.exit(2)
shim = os.environ["WARM_EDITOR_SHIM"]
os.execv(shim, [shim, *arguments])
"""


def lix_shim() -> Path:
    lix = shutil.which("lix")
    if lix is None or not (Path(lix).parent / "haxe").exists():
        raise SystemExit("the warm editor test requires lix and its haxe shim on PATH")
    return Path(lix).parent / "haxe"


def tools(directory: Path) -> Path:
    """A directory with the recording `haxe` and links to the real `lix` and `haxelib`: wphx takes the haxe next to lix as the Lix shim."""
    shim = lix_shim()
    directory.mkdir(parents=True)
    haxe = directory / "haxe"
    haxe.write_text(RECORDING_HAXE, encoding="utf-8")
    haxe.chmod(0o755)
    (directory / "lix").symlink_to(shim.parent / "lix")
    if (shim.parent / "haxelib").exists():
        (directory / "haxelib").symlink_to(shim.parent / "haxelib")
    return directory


def copy_example(directory: str, destination: Path) -> Path:
    """The example's tracked and untracked-but-not-ignored files, as a fresh clone has them."""
    listed = subprocess.run(
        ["git", "-C", str(REPOSITORY), "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", directory],
        check=True,
        capture_output=True,
    ).stdout.decode()
    for name in (Path(entry) for entry in listed.split("\0") if entry):
        if (REPOSITORY / name).is_file():
            target = destination / name.relative_to(directory)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPOSITORY / name, target)
    return destination


def runtime(argument: str | None, scratch: Path) -> list[str]:
    """The wphx command; with no browser SDK next to the entry, a private copy of its runtime with the SDK exposed."""
    entry = PACKAGE / "build/wphx.js" if argument is None else Path(argument).resolve()
    if not entry.is_file():
        raise SystemExit(f"no wphx entry at {entry}: run npm --prefix packages/cli run build")
    if not (entry.parent / "browser-sdk").exists():
        private = scratch / "runtime"
        shutil.copytree(entry.parent, private, symlinks=True)
        subprocess.run(["bash", str(REPOSITORY / "scripts/scaffold/expose-browser-sdk.sh"), str(private)], check=True)
        entry = private / entry.name
    return ["node", str(entry)]


class Compile:
    """The editor compile of one project, as wphx passed it, with its private directory moved to `root`."""

    def __init__(self, wphx: list[str], project: Path, work: Path) -> None:
        capture = work / "capture"
        capture.mkdir(parents=True)
        environment = {
            **os.environ,
            "PATH": str(tools(work / "tools")) + os.pathsep + os.environ.get("PATH", ""),
            "WARM_EDITOR_MAIN": EDITOR_MAIN,
            "WARM_EDITOR_CAPTURE": str(capture),
            "WARM_EDITOR_SHIM": str(lix_shim()),
        }
        built = subprocess.run(wphx + ["build", "--json"], cwd=project, env=environment, text=True, capture_output=True, timeout=900)
        if not (capture / "compile.json").is_file():
            raise SystemExit(f"wphx build of {project.name} ran no editor compile:\n{built.stdout[-3000:]}{built.stderr[-3000:]}")
        recorded = json.loads((capture / "compile.json").read_text(encoding="utf-8"))
        self.cwd = recorded["cwd"]
        self.root = work / "editor"
        self.root.mkdir()
        shutil.copytree(capture / "api", self.root / "api")
        for path in (capture / "files").iterdir():
            shutil.copyfile(path, self.root / path.name)
        previous = recorded["root"]
        self.arguments = [argument.replace(previous, str(self.root)) for argument in recorded["arguments"]]
        if any(previous in argument for argument in self.arguments):
            raise SystemExit(f"an argument still names wphx's private directory: {self.arguments}")
        self.directories = recorded["directories"]
        self.outputs = sorted({directory.split("/")[0] for directory in self.directories})

    def run(self, haxe: Path, port: int | None) -> subprocess.CompletedProcess[str]:
        """One compile, into freshly made output directories (the API stays)."""
        for top in self.outputs:
            shutil.rmtree(self.root / top, ignore_errors=True)
        for directory in self.directories:
            (self.root / directory).mkdir(parents=True, exist_ok=True)
        connect = [] if port is None else ["--connect", str(port)]
        return subprocess.run([str(haxe), *connect, *self.arguments], cwd=self.cwd, text=True, capture_output=True, timeout=600)

    def snapshot(self, destination: Path) -> None:
        destination.mkdir(parents=True)
        for top in self.outputs:
            shutil.copytree(self.root / top, destination / top)


def error_lines(result: subprocess.CompletedProcess[str]) -> list[str]:
    return [line for line in (result.stderr + result.stdout).splitlines() if line.strip() and " : Warning : " not in line]


def apply(project: Path, step: Step) -> None:
    for edit in step.edits:
        path = project / edit.path
        before = path.stat()
        text = path.read_text(encoding="utf-8")
        if text.count(edit.old) != 1:
            raise SystemExit(f"edit anchor {edit.old!r} is not in {edit.path} exactly once")
        path.write_text(text.replace(edit.old, edit.new), encoding="utf-8")
        if step.same_second:
            os.utime(path, ns=(before.st_atime_ns, before.st_mtime_ns))


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def check_example(wphx: list[str], haxe: Path, example: Example, scratch: Path) -> list[str]:
    name = Path(example.directory).name
    work = scratch / name
    project = copy_example(example.directory, work / "project")
    compile = Compile(wphx, project, work)
    port = free_port()
    log = (work / "server.log").open("w", encoding="utf-8")
    server = subprocess.Popen(
        [str(haxe), "--wait", str(port)], cwd=compile.cwd, stdout=log, stderr=subprocess.STDOUT, start_new_session=True
    )
    failures: list[str] = []
    try:
        for _ in range(300):
            if subprocess.run([str(haxe), "--connect", str(port), "-version"], cwd=compile.cwd, capture_output=True).returncode == 0:
                break
            time.sleep(0.1)
        else:
            raise SystemExit("the Haxe compile server did not answer")
        for index, step in enumerate(example.steps, start=1):
            apply(project, step)
            started = time.monotonic()
            warm = compile.run(haxe, port)
            warm_seconds = time.monotonic() - started
            compile.snapshot(work / f"warm-{index}")
            started = time.monotonic()
            cold = compile.run(haxe, None)
            cold_seconds = time.monotonic() - started
            compile.snapshot(work / f"cold-{index}")
            problems: list[str] = []
            if step.fails:
                if warm.returncode == 0 or cold.returncode == 0:
                    problems.append(f"expected both compiles to fail; warm exit {warm.returncode}, cold exit {cold.returncode}")
                elif error_lines(warm) != error_lines(cold):
                    problems.append("the error lines differ:\n  warm: " + "\n  warm: ".join(error_lines(warm))
                                    + "\n  cold: " + "\n  cold: ".join(error_lines(cold)))
                elif step.errors is not None and len(error_lines(cold)) != step.errors:
                    problems.append(f"expected {step.errors} error lines:\n  " + "\n  ".join(error_lines(cold)))
            elif warm.returncode != 0 or cold.returncode != 0:
                problems.append(f"warm exit {warm.returncode}, cold exit {cold.returncode}:\n" + "\n".join(error_lines(warm) + error_lines(cold))[:3000])
            else:
                tree = subprocess.run(
                    ["diff", "-r", str(work / f"warm-{index}"), str(work / f"cold-{index}")], text=True, capture_output=True, check=False
                )
                if tree.returncode != 0:
                    problems.append("diff -r of the warm and cold outputs:\n" + (tree.stdout + tree.stderr)[:3000])
            label = f"{name} {index}. {step.name} (warm {warm_seconds:.1f} s, cold {cold_seconds:.1f} s)"
            if problems:
                failures.append(f"{name} {index}. {step.name}: " + "; ".join(problems))
                print(f"✗ {label}\n  " + "\n  ".join(problems), flush=True)
            else:
                print(f"✓ {label}", flush=True)
    finally:
        # The Lix shim runs the server as its child: stop the whole process group.
        os.killpg(server.pid, signal.SIGTERM)
        server.wait(timeout=30)
        log.close()
    return failures


# `--dev`: wphx dev itself, on Recipe Cards (examples/first-vertical), against cold `wphx build`s.
DEV_EXAMPLE = "examples/first-vertical"
DEV_SLUG = "recipe-cards"
OUTPUT = Path("build/wordpress")
ZIP = Path("dist") / f"{DEV_SLUG}.zip"
RECEIPT = Path(".wphx/runtime/php-quality-reuse.json")
EDITOR_ENTRY = "wordpresshx.EditorEntry"

PANTRY = """package recipe.cards.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/** A sidebar of the block editor that the warm editor test adds. */
final class Pantry {
\tpublic static function render():ReactNode {
\t\treturn <p className="pantry">{tr("Flour and salt")}</p>;
\t}
}
"""

# (file below src/recipe/cards, anchor, text with a comment or a `//` in markup): the test writes them before the first build.
# Comments in files without markup or type parameters end with " 0", comments in files with markup with " 0b", and a `//` in
# markup with "// note 0"; steps rewrite each kind.
COMMENTS = (
    ("editor/CardEditor.hx", "final id = props.attributes.recipe;", "final id = props.attributes.recipe; // view 0b"),
    ("editor/import.hx", "// A type imported here", "// imports 0. A type imported here"),
    ("editor/LatestRecipesEditor.hx", "{tr('Latest recipes: ${attributes.count}')}</p>", "{tr('Latest recipes: ${attributes.count}')} // note 0</p>"),
    ("markup/RecipeCard.hx", "settings:CardSettings):ServerMarkup {", "settings:CardSettings):ServerMarkup { // render 0b"),
    ("markup/RecipeCard.hx", "\t\t</article>;", "\t\t</article>; // after the markup 0b"),
    ("markup/RecipeCard.hx", "{recipe.dish}</a></h2>", "{recipe.dish} // note 0</a></h2>"),
    ("markup/import.hx", "// A type imported here", "// imports 0. A type imported here"),
    ("Recipe.hx", "public final minutes = 30;", "public final minutes = 30; // minutes 0"),
    ("Site.hx", 'icon: "carrot",', 'icon: "carrot", // icon 0'),
)

# The class that reflaxe.php compiles from markup/RecipeCard.hx, below the plugin folder.
RECIPE_CARD_CLASS = "includes/markup/modules/6_recipe/5_cards/6_markup/10_RecipeCard/10_RecipeCard.php"

# A module whose text a block view imports into its markup (tink_hxx's `{import "file"}`): its comment is markup text there.
SNIPPET = """package recipe.cards.snippets; // imported 0
class Note {}
"""

# A function whose `@:markup` string imports SNIPPET's text: the markup parser reads the string's value, so `\x69` is an `i`.
ESCAPED_IMPORT = """
\tstatic function note():BrowserNode {
\t\treturn @:markup "<span>{\\x69mport '../snippets/Note.hx'}</span>";
\t}
"""

# The panel of a recipe's fields, the example's own editor entry: the test takes it out before the first build, so that the
# sidebar that a step adds is the first one.
PANEL_ENTRY = """,
\t\teditor: [Editor.metaPanel(Recipe, {title: "Recipe details"})]
"""

SIDEBAR_ENTRY = """\t\teditor: [
\t\t\tEditor.sidebar(Pantry.render, {title: "Pantry", postTypes: ["post"]})
\t\t],
\t\tblocks: ["""


def import_warm_server():
    """packages/cli/scripts/test-warm-server.py, for its `wphx dev` session and its recording `haxe`."""
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import importlib

    return importlib.import_module("test-warm-server")


def editor_requests(log: Path, start: int) -> list[dict[str, object]]:
    """The editor compile requests in the server log after line `start`: which script, the cached modules typed again, the modules reused, the classes typed."""
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()[start:]
    found: list[dict[str, object]] = []
    current: dict[str, object] | None = None
    for line in lines:
        if line.startswith("Processing Arguments ["):
            current = None
            if EDITOR_ENTRY in line:
                current = {"script": "extensions" if "wordpress-hx-editor-extensions" in line else "blocks", "retyped": [], "reused": 0, "classes": None}
                found.append(current)
        elif current is not None:
            skipped = re.search(r"skipping (\S+) \((.*)\)", line)
            if skipped:
                current["retyped"].append(skipped.group(1))
                current.setdefault("reasons", {})[skipped.group(1)] = skipped.group(2)
            elif re.search(r"reusing \S+", line):
                current["reused"] = int(current["reused"]) + 1
            stats = re.match(r"Stats = \d+ files, (\d+) classes", line)
            if stats:
                current["classes"] = int(stats.group(1))
    return found


def server_memory(project: Path) -> str:
    """The memory of the Haxe binary of wphx dev's compile server: the process the lease names (the Lix shim) or one below
    it, as the shim starts the binary as its child. On macOS, its footprint (`footprint`), which counts the compressed pages
    that its resident size leaves out under memory pressure; elsewhere, its resident size."""
    lease = project / ".wphx/runtime/compiler-server.json"
    if not lease.is_file():
        return "no server"
    pending = [int(json.loads(lease.read_text(encoding="utf-8"))["serverPid"])]
    listing = subprocess.run(["ps", "-axo", "pid=,ppid=,rss=,command="], text=True, capture_output=True, check=False).stdout
    processes = []
    for line in listing.splitlines():
        fields = line.split(None, 3)
        if len(fields) == 4:
            processes.append((int(fields[0]), int(fields[1]), int(fields[2]), fields[3]))
    while pending:
        pid = pending.pop()
        for process, parent, rss, command in processes:
            if process == pid and "--wait" in command and not command.startswith("node ") and "/haxe " in command:
                if sys.platform == "darwin":
                    measured = re.search(r"Footprint: ([0-9.]+ [KMG]B)", subprocess.run(["footprint", str(pid)], text=True, capture_output=True).stdout)
                    return f"footprint {measured.group(1)}" if measured else "footprint unknown"
                return f"RSS {rss // 1024} MB"
            if parent == pid:
                pending.append(process)
    return "no server"


class DevChecks:
    """wphx dev on a copy of Recipe Cards, edit by edit, each step against a cold `wphx build` of the same source."""

    def __init__(self, wphx: list[str], scratch: Path) -> None:
        self.wphx = wphx
        self.scratch = scratch
        self.warm_server = import_warm_server()
        self.failures: list[str] = []
        self.log = scratch / "haxe-server.log"
        self.log.touch()
        self.calls = scratch / "path-haxe.log"
        self.calls.touch()
        self.environment = {
            **os.environ,
            "PATH": str(self.warm_server.tools(scratch / "tools", self.log, self.calls)) + os.pathsep + os.environ.get("PATH", ""),
        }
        self.dev = copy_example(DEV_EXAMPLE, scratch / "dev" / DEV_SLUG)
        # Every cold build starts from a copy of the project made before any build.
        self.template = scratch / "template" / DEV_SLUG
        shutil.copytree(self.dev, self.template, symlinks=True)
        self.cold: Path | None = None
        self.cold_builds = 0
        self.memory: list[str] = []

    def cold_build(self) -> subprocess.CompletedProcess[str]:
        previous = self.cold
        self.cold_builds += 1
        cold = self.scratch / f"cold-{self.cold_builds}" / DEV_SLUG
        shutil.copytree(self.template, cold, symlinks=True)
        for relative in ("src", "test", "assets"):
            shutil.rmtree(cold / relative, ignore_errors=True)
            if (self.dev / relative).exists():
                shutil.copytree(self.dev / relative, cold / relative, symlinks=True)
        if previous is not None:
            # Only the PHP quality receipt comes along: it decides whether the PHP tools run again, never what is published.
            if (previous / RECEIPT).is_file():
                (cold / RECEIPT).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(previous / RECEIPT, cold / RECEIPT)
            shutil.rmtree(previous.parent)
        self.cold = cold
        return subprocess.run(self.wphx + ["build", "--json"], cwd=cold, env=self.environment, text=True, capture_output=True, timeout=900)

    def compare(self, unchanged: bool) -> list[str]:
        """The output root and the ZIP, leaving out what test-warm-server.py leaves out: wphx dev runs the full PHP quality gate
        after publishing, so its plugin may lack the gate's report and its ownership manifest the gate's entries; and after an
        unchanged step, the files that record a build's inputs still name the source wphx dev last published."""
        assert self.cold is not None
        problems = []
        skipped = ["-x", "php-quality.json", "-x", "_GeneratedFiles.json"]
        if unchanged:
            skipped += ["-x", "effective-inputs.json"]
        tree = subprocess.run(
            ["diff", "-r", *skipped, str(self.dev / OUTPUT), str(self.cold / OUTPUT)], text=True, capture_output=True, check=False
        )
        if tree.returncode != 0:
            problems.append("diff -r of the output roots:\n" + (tree.stdout + tree.stderr)[:3000])
        report = OUTPUT / ".wphx/php-quality.json"
        if (self.dev / report).exists() and (self.dev / report).read_bytes() != (self.cold / report).read_bytes():
            problems.append("wphx dev published a PHP quality report that differs from the cold build's")
        if not unchanged:
            manifest = OUTPUT / "_GeneratedFiles.json"
            dev, cold = (self.warm_server.without_quality_gate(json.loads((root / manifest).read_text(encoding="utf-8"))) for root in (self.dev, self.cold))
            if dev != cold:
                problems.append("the ownership manifests differ beyond the PHP quality gate's entries")
        archive = subprocess.run(["cmp", str(self.dev / ZIP), str(self.cold / ZIP)], text=True, capture_output=True, check=False)
        if archive.returncode != 0:
            problems.append("cmp of the ZIPs: " + (archive.stdout + archive.stderr).strip())
        maps = self.warm_server.source_maps(self.cold)
        if not maps or self.warm_server.source_maps(self.dev) != maps:
            problems.append("the source maps beside the ZIPs differ")
        return problems

    @staticmethod
    def failed_messages(events) -> list[str]:
        return sorted(
            str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in events
            if value.get("event") == "diagnostic" and value.get("status") == "failed"
        )

    def step(
        self,
        session,
        name: str,
        edit,
        scripts: tuple[str, ...],
        fails: bool = False,
        fresh: tuple[str, ...] = (),
        new_server: bool = False,
        comments_only: bool = False,
        published: bool = False,
        cold: bool = True,
        published_texts: tuple[tuple[str, str], ...] = (),
    ) -> None:
        """One edit. `scripts`: the editor compiles the build runs. `fresh`: scripts whose defines are new to the server, so their
        request starts a new cache. `new_server`: the step stops the server, so wphx dev must start one new one. `comments_only`:
        the save changes only the text of line comments, so wphx dev must compile nothing (no typing stage, no server request)
        and report the reason `unchanged` with the detail `comments-only`. `published`: the plugin's files change, so wphx dev
        must publish (not report `unchanged`). `cold`: compare with a cold build; a step that only needs to show that wphx dev
        compiled and published leaves it out (each costs a cold build of Recipe Cards) and names instead, in `published_texts`,
        texts that files of the published plugin must hold (path below the plugin folder, text)."""
        before = len(session.events)
        log_start = len(self.log.read_text(encoding="utf-8", errors="replace").splitlines())
        calls_start = len(self.calls.read_text(encoding="utf-8").splitlines())
        started = time.monotonic()
        edit()
        outcome_index = session.settle(before)
        seconds = session.arrivals[outcome_index] - started
        outcome = session.events[outcome_index]
        messages = self.failed_messages(session.events[before:outcome_index + 1])
        # Before the cold build, whose own direct editor compile goes through the same `haxe` on PATH.
        calls = self.calls.read_text(encoding="utf-8").splitlines()[calls_start:]
        cold_build = self.cold_build() if cold or fails else None
        problems: list[str] = []
        payload = outcome.get("payload") if isinstance(outcome.get("payload"), dict) else {}
        compiled = any(
            value.get("event") == "stage-started" and value.get("stage") == "haxe-typing-and-plan" for value in session.events[before:outcome_index + 1]
        )
        server_requests = self.warm_server.requests(self.log, log_start)
        if comments_only:
            if (payload.get("reason"), payload.get("detail")) != ("unchanged", "comments-only"):
                problems.append(f"expected the reason unchanged with the detail comments-only, got {payload.get('reason')} {payload.get('detail')}")
            if compiled or server_requests:
                problems.append(f"wphx dev compiled ({len(server_requests)} typing, settings or private PHP requests)")
        elif payload.get("detail") == "comments-only":
            problems.append("wphx dev compiled nothing for a save that is not only comment text")
        if published and payload.get("reason") == "unchanged":
            problems.append("expected a publish, wphx dev published nothing")
        replaced = [value for value in session.events[before:outcome_index + 1] if value.get("event") == "compiler-server-ready"]
        if new_server and len(replaced) != 1:
            problems.append(f"expected wphx dev to start one new compile server, it started {len(replaced)}")
        elif not new_server and replaced:
            problems.append("wphx dev replaced its compile server, whose new cache would hide what the step checks")
        if fails and cold_build is not None:
            cold_messages = self.failed_messages(json.loads(line) for line in cold_build.stdout.splitlines() if line.startswith("{"))
            if outcome.get("event") != "build-retained":
                problems.append("wphx dev published a source that does not compile")
            if cold_build.returncode == 0:
                problems.append("the cold wphx build passed a source that does not compile")
            if not messages or messages != cold_messages:
                problems.append(f"wphx dev reported {messages}, the cold build {cold_messages}")
        elif outcome.get("event") != "build-published":
            problems.append(f"wphx dev did not publish: {messages}")
        elif cold_build is None:
            plugin = self.dev / OUTPUT / DEV_SLUG
            for relative, text in published_texts:
                path = plugin / relative
                if not path.is_file() or text not in path.read_text(encoding="utf-8"):
                    problems.append(f"the published {relative} does not hold {text!r}")
        elif cold_build.returncode != 0:
            problems.append(
                f"wphx dev published, but the cold wphx build exited {cold_build.returncode}: {(cold_build.stdout + cold_build.stderr)[-2000:]}"
            )
        else:
            problems.extend(self.compare(payload.get("reason") == "unchanged"))
        # Every editor compile is a request to the server: the Lix shim on PATH sends it with --connect.
        direct = [call for call in calls if EDITOR_ENTRY in call and "--connect" not in call.split()]
        if direct:
            problems.append(f"{len(direct)} editor compiles ran without the compile server")
        served = editor_requests(self.log, log_start)
        expected = list(scripts) if not fails else [script for script in scripts if script in [request["script"] for request in served]]
        if [request["script"] for request in served] != expected:
            problems.append(f"expected editor requests for {expected}, the server logged {[request['script'] for request in served]}")
        project = set(self.warm_server.modules(self.dev / "src"))
        for request in served:
            if new_server or request["script"] in fresh:
                continue
            if int(request["reused"]) == 0:
                problems.append(f"the {request['script']} request reused no module")
            outside = [module for module in sorted(set(request["retyped"])) if module not in project and module != EDITOR_ENTRY]
            if outside:
                reasons = request.get("reasons", {})
                problems.append(f"the {request['script']} request typed again {len(outside)} modules outside the project, such as "
                                + "; ".join(f"{module} ({reasons.get(module, '?')})" for module in outside[:6]))
        memory = server_memory(self.dev)
        self.memory.append(f"{name}: {memory}")
        counts = ", ".join(f"{request['script']} typed {request['classes']} classes ({request['reused']} modules reused)" for request in served)
        print(f"  {name}: {outcome.get('event')} after {seconds:.1f} s; editor requests: {counts or 'none'}; server {memory}", flush=True)
        if problems:
            self.failures.append(f"{name}: " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    def stop_server(self) -> None:
        """Stop the compile server that wphx dev owns, as a crash would."""
        port = json.loads((self.dev / ".wphx/runtime/compiler-server.json").read_text(encoding="utf-8"))["port"]
        # "[-]-wait" matches "--wait" without being read as an option.
        pattern = f"[-]-wait {port}"
        subprocess.run(["pkill", "-f", pattern], check=False)
        deadline = time.monotonic() + 30
        while subprocess.run(["pgrep", "-f", pattern], capture_output=True, check=False).returncode == 0:
            if time.monotonic() > deadline:
                raise SystemExit("the compile server did not stop")
            time.sleep(0.2)

    def run(self) -> None:
        source = self.dev / "src/recipe/cards"
        # The line comments, and the `//` texts in markup, that steps below rewrite, in place before the first build, and no panel.
        for relative, old, new in (*COMMENTS, ("Site.hx", PANEL_ENTRY, "\n")):
            path = source / relative
            text = path.read_text(encoding="utf-8")
            if text.count(old) != 1:
                raise SystemExit(f"comment anchor {old!r} is not in {path} exactly once")
            path.write_text(text.replace(old, new), encoding="utf-8")
        session = self.warm_server.Session(self.wphx, self.dev, self.environment)
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            problems = []
            if not any(value.get("event") == "compiler-server-ready" for value in session.events[: ready + 1]):
                problems.append("wphx dev did not start its compile server")
            cold = self.cold_build()
            if cold.returncode != 0:
                problems.append(f"the cold wphx build failed: {(cold.stdout + cold.stderr)[-2000:]}")
            else:
                problems.extend(self.compare(False))
            served = editor_requests(self.log, 0)
            if [request["script"] for request in served] != ["blocks"]:
                problems.append(f"the initial build's editor requests: {[request['script'] for request in served]}")
            memory = server_memory(self.dev)
            self.memory.append(f"initial build: {memory}")
            print(f"  initial build; server {memory}", flush=True)
            if problems:
                self.failures.append("initial build: " + "; ".join(problems))
                print("✗ initial build\n  " + "\n  ".join(problems), flush=True)
            else:
                print("✓ initial build", flush=True)

            def edit(path: Path, old: str, new: str, same_second: bool = False):
                def apply() -> None:
                    before = path.stat()
                    text = path.read_text(encoding="utf-8")
                    if text.count(old) != 1:
                        raise SystemExit(f"edit anchor {old!r} is not in {path} exactly once")
                    self.warm_server.write(path, text.replace(old, new))
                    if same_second:
                        os.utime(path, ns=(before.st_atime_ns, before.st_mtime_ns))
                return apply

            def add_asset() -> None:
                self.warm_server.write(self.dev / "assets/warm-editor.txt", "an asset, so that no Haxe file changes\n")

            def add_sidebar() -> None:
                self.warm_server.write(source / "editor/Pantry.hx", PANTRY)
                edit(source / "Site.hx", "\t\tblocks: [", SIDEBAR_ENTRY)()

            def stop_then_edit() -> None:
                self.stop_server()
                edit(source / "editor/CardEditor.hx", "final class CardEditor {", "// after the server stopped\nfinal class CardEditor {")()

            blocks = ("blocks",)
            both = ("blocks", "extensions")
            view = source / "editor/CardEditor.hx"
            self.step(session, "an asset added (no Haxe file changes)", add_asset, blocks)
            self.step(session, "a comment in a block view", edit(view, "final class CardEditor {", "// a comment\nfinal class CardEditor {"), blocks)
            self.step(session, "a text in a block view", edit(view, 'tr("Choose a recipe")', 'tr("Choose one recipe")'), blocks)
            self.step(session, "another text in the block view, within the same second",
                      edit(view, 'tr("Loading the recipes.")', 'tr("Loading every recipe")', same_second=True), blocks)
            self.step(session, "a block's title in the entry point", edit(source / "Site.hx", 'title: "Recipe card",', 'title: "Recipe card, warm",'), blocks)

            def rewrite_comments(ending: str) -> None:
                for relative, old, new in COMMENTS:
                    if new.endswith(ending) or ending + "." in new:
                        edit(source / relative, new, new.replace(ending, " 1, now longer: é 日本"))()

            self.step(
                session,
                "line comments in both import.hx, an attributes class and the entry point (no markup, no type parameters)",
                lambda: rewrite_comments(" 0"),
                (),
                comments_only=True,
            )
            # A file with markup stands for its bytes: the save is built, and publishes nothing new.
            self.step(
                session,
                "line comments in a block view and a markup function, which hold markup",
                lambda: rewrite_comments(" 0b"),
                blocks,
                cold=False,
            )

            def markup_texts() -> None:
                edit(source / "markup/RecipeCard.hx", "{recipe.dish} // note 0</a></h2>", "{recipe.dish} // note 1</a></h2>")()
                edit(source / "editor/LatestRecipesEditor.hx", " // note 0</p>", " // note 1</p>")()

            self.step(
                session,
                "the text after // in the markup of a markup function and of a block view",
                markup_texts,
                blocks,
                published=True,
                cold=False,
                published_texts=((RECIPE_CARD_CLASS, "// note 1"), ("editor/editor.js", "// note 1")),
            )

            def import_from_string() -> None:
                (source / "snippets").mkdir()
                self.warm_server.write(source / "snippets/Note.hx", SNIPPET)
                view = source / "editor/LatestRecipesEditor.hx"
                edit(view, "// note 1</p>", "// note 1 {note()}</p>")()
                edit(view, "final class LatestRecipesEditor {", "final class LatestRecipesEditor {" + ESCAPED_IMPORT)()

            self.step(
                session,
                "a block view whose @:markup string imports a module's text, with escapes",
                import_from_string,
                blocks,
                published=True,
                cold=False,
                published_texts=(("editor/editor.js", "// imported 0"),),
            )
            self.step(
                session,
                "a comment in the imported module, whose text the markup holds",
                edit(source / "snippets/Note.hx", "// imported 0", "// imported 1"),
                blocks,
                published=True,
                cold=False,
                published_texts=(("editor/editor.js", "// imported 1"),),
            )
            self.step(session, "a sidebar added (an editor entry and its view)", add_sidebar, both, fresh=("extensions",))
            self.step(session, "the sidebar's title in the editor entry", edit(source / "Site.hx", 'title: "Pantry"', 'title: "Pantry shelf"'), both)
            self.step(session, "a text in the sidebar view, within the same second",
                      edit(source / "editor/Pantry.hx", 'tr("Flour and salt")', 'tr("Flour, salt and yeast")', same_second=True), both)
            self.step(session, "a type error in a block view", edit(view, "value={'$id'}", "value={id}"), both, fails=True)
            self.step(session, "its fix", edit(view, "value={id}", "value={'$id'}"), both)
            self.step(session, "the compile server stopped, then a comment", stop_then_edit, both, new_server=True)
        finally:
            code = session.stop()
            print(f"  wphx dev exited with {code}", flush=True)
            kept = os.environ.get("WARM_EDITOR_KEEP_LOG")
            if kept:
                shutil.copyfile(self.log, kept)
        print("server memory: " + "; ".join(self.memory), flush=True)


def main() -> None:
    arguments = sys.argv[1:]
    dev = "--dev" in arguments
    arguments = [argument for argument in arguments if argument != "--dev"]
    argument = arguments[0] if arguments else None
    haxe = lix_shim()
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    # Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
    with tempfile.TemporaryDirectory(prefix="wordpresshx-warm-editor-", dir=temporary_parent) as raw:
        scratch = Path(raw).resolve()
        wphx = runtime(argument, scratch)
        failures: list[str] = []
        if dev:
            checks = DevChecks(wphx, scratch)
            checks.run()
            failures = checks.failures
        else:
            for example in EXAMPLES:
                failures += check_example(wphx, haxe, example, scratch)
    if failures:
        raise SystemExit("warm editor compile checks failed:\n" + "\n".join(failures))
    print("warm editor compile checks passed")


if __name__ == "__main__":
    main()
