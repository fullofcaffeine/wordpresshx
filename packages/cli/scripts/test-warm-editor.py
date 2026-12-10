#!/usr/bin/env python3
"""Check that a plugin's editor compile on a warm Haxe compile server writes what a cold compile writes.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-warm-editor.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. When no
`browser-sdk` sits next to it (scripts/scaffold/expose-browser-sdk.sh), the
test exposes the SDK in a private copy of the runtime. CI runs this script in
the blocks lane of scripts/scaffold/test-production.sh.

wphx builds a plugin's editor scripts with Genes: one Haxe compile of the
packaged `wordpresshx.EditorEntry` and the project's sources for the block
script, and one for the editor extensions script (PluginEditorBuild). wphx
dev will send these compiles to its `haxe --wait` server
(wordpresshx-sdk-plan.7.9). A compile server reuses the typed module of a file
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
  block view, then 8. its fix;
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
"""

from __future__ import annotations

import json
import os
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


@dataclass
class Example:
    directory: str
    steps: list[Step]


RECIPE_EDITOR = "src/recipe/cards/editor/RecipeEditor.hx"
RECIPE_SITE = "src/recipe/cards/Site.hx"
SIDEBAR_SITE = "src/todo/readiness/Site.hx"
LAB_SITE = "src/todo/lab/Site.hx"

EXAMPLES = [
    Example(
        "examples/first-vertical",
        [
            Step("first request"),
            Step("the same source again"),
            Step("a text in a block view", [Edit(RECIPE_EDITOR, 'tr("Dish name")', 'tr("Name of the dish")')]),
            Step(
                "another text in the block view, within the same second",
                [Edit(RECIPE_EDITOR, 'tr("Add 5 minutes")', 'tr("Add ten minutes")')],
                same_second=True,
            ),
            Step("a block's title in the entry point", [Edit(RECIPE_SITE, 'title: "Recipe card",', 'title: "Recipe card, warm",')]),
            Step(
                "a default in the attributes class",
                [Edit("src/recipe/cards/Recipe.hx", 'public final dish = "Untitled dish";', 'public final dish = "A new dish";')],
            ),
            Step(
                "a type error in a block view",
                [Edit(RECIPE_EDITOR, "value={attributes.dish}", "value={attributes.dishName}")],
                fails=True,
            ),
            Step("its fix", [Edit(RECIPE_EDITOR, "value={attributes.dishName}", "value={attributes.dish}")]),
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


def main() -> None:
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    haxe = lix_shim()
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    # Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
    with tempfile.TemporaryDirectory(prefix="wordpresshx-warm-editor-", dir=temporary_parent) as raw:
        scratch = Path(raw).resolve()
        wphx = runtime(argument, scratch)
        failures: list[str] = []
        for example in EXAMPLES:
            failures += check_example(wphx, haxe, example, scratch)
    if failures:
        raise SystemExit("warm editor compile checks failed:\n" + "\n".join(failures))
    print("warm editor compile checks passed")


if __name__ == "__main__":
    main()
