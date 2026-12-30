#!/usr/bin/env python3
"""Check what wphx says about its own commands: the help, a mistyped command line, the output of `wphx new` and `wphx init`, and `wphx lock`.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-command-line.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs this script in the `haxe (cli)` job.

The help and the option parsers are separate code, so the test holds them together: every option that a help page
shows is one that its command accepts, and `wphx --help` names every command that the test knows.
"""

from __future__ import annotations

import json
import os
import re
import shlex
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parent.parent
COMMANDS = ("setup", "new", "init", "dev", "check", "test", "build", "doctor", "trace", "lock", "inspect", "clean", "generated-output")
# A complete command line for each command, so that an error is about the option under test and nothing else.
WHOLE = {"init": ["plugin"], "new": ["plugin", "shop"], "trace": ["error.txt"], "generated-output": ["enable", "--root", "wordpress"]}


class Wphx:
    def __init__(self, entry: Path, folder: Path) -> None:
        self.entry = entry
        self.folder = folder

    def run(self, *arguments: str, status: int = 0, folder: Path | None = None) -> str:
        result = subprocess.run(["node", str(self.entry), *arguments], cwd=folder or self.folder, capture_output=True, text=True, check=False, timeout=120)
        output = result.stdout + result.stderr
        assert result.returncode == status, f"wphx {' '.join(arguments)} exited {result.returncode}, not {status}:\n{output}"
        return output

    def fails(self, *arguments: str) -> str:
        """The output of a command line that stops, whatever its status."""
        result = subprocess.run(["node", str(self.entry), *arguments], cwd=self.folder, capture_output=True, text=True, check=False, timeout=120)
        assert result.returncode != 0, f"wphx {' '.join(arguments)} did not fail"
        return result.stderr


def check_help(wphx: Wphx) -> None:
    overview = wphx.run("--help")
    assert overview == wphx.run("help") == wphx.run("-h")
    assert wphx.run("--version").strip() == json.loads((PACKAGE / "package.json").read_text())["version"]
    listed = set(re.findall(r"^  ([a-z-]+)", overview, re.MULTILINE))
    assert listed == set(COMMANDS), listed
    for command in COMMANDS:
        page = wphx.run(command, "--help")
        assert page.startswith(f"Usage: wphx {command}"), page
        assert page == wphx.run("help", command) == wphx.run(command, "-h") == wphx.run(command, *WHOLE.get(command, []), "--help")
        for option, value in re.findall(r"^  (--[a-z-]+)([ =]\S+)?", page, re.MULTILINE):
            if option in WHOLE.get(command, []):
                continue
            words = [option] if value == "" else [option + value] if value[0] == "=" else [option, {"interp,php,node": "interp"}.get(value[1:], "nowhere")]
            # The folder of the test has no project, so every command stops there: after it has read its options.
            error = wphx.fails(command, *WHOLE.get(command, []), *words) if option not in ("--dry-run", "--json") or command not in ("new", "init") else ""
            assert "unknown" not in error and "WPHX0001" not in error and "Use: wphx" not in error, f"wphx {command} {' '.join(words)}: {error}"


def check_mistakes(wphx: Wphx) -> None:
    for arguments, fixes in (
        (["chek"], ["Did you mean `wphx check`?", "`wphx --help` lists the commands."]),
        (["help", "biuld"], ["Did you mean `wphx build`?", "`wphx --help` lists the commands."]),
        (["frobnicate"], ["`wphx --help` lists the commands."]),
        ([], ["`wphx --help` lists the commands."]),
        (["check", "--jsn"], ["Did you mean `--json`?", "Use: wphx check [options]. `wphx check --help` shows the options."]),
        (["dev", "--service=none"], ["Did you mean `--services`?", "Use: wphx dev [options]. `wphx dev --help` shows the options."]),
        (["setup", "now"], ["Use: wphx setup. `wphx setup --help` shows the options."]),
    ):
        error = wphx.run(*arguments, status=2)
        assert re.findall(r"^  fix: (.*)$", error, re.MULTILINE) == fixes, f"wphx {' '.join(arguments)}: {error}"
    assert "Did you mean `--project`?" in wphx.run("new", "plugin", "shop", "--projet", ".", status=2)


def check_new(wphx: Wphx) -> None:
    plan = wphx.run("new", "plugin", "quiet-shop", "--dry-run")
    assert plan.startswith("Nothing was written.") and "\n  src/quiet/shop/Site.hx\n" in plan, plan
    assert not (wphx.folder / "quiet-shop").exists()
    made = wphx.run("new", "plugin", "quiet-shop")
    assert "Made the plugin project quiet-shop in quiet-shop/: 15 new files.\n\nNext:\n  cd quiet-shop\n  wphx dev " in made, made
    theme = wphx.run("new", "theme", "quiet-press")
    assert "Made the theme project quiet-press in quiet-press/: 19 new files." in theme and "dist/quiet-press.zip" in theme, theme
    for output in (made, theme):
        assert re.search(r"[0-9a-f]{64}", output) is None, output
    # Each folder and file that a README names is there, or is what a build writes.
    for project in ("quiet-shop", "quiet-press"):
        root = wphx.folder / project
        named = re.findall(r"^- `([^`]+)`", (root / "README.md").read_text(), re.MULTILINE)
        assert len(named) >= 6, named
        for path in named:
            if path == "import.hx":
                assert len(list(root.rglob("import.hx"))) == 2
            else:
                assert path in ("build/", "dist/") or (root / path).exists(), f"{project}/README.md names {path}, which is not there"


def check_init(wphx: Wphx) -> None:
    """A kind is required. Each existing folder gets the selected WordPress entry point in place."""
    for kind, name in (("plugin", "local-shop"), ("theme", "local-press")):
        root = wphx.folder / (name if kind == "plugin" else "My Press")
        root.mkdir()
        arguments = ["init", kind] if kind == "plugin" else ["init", kind, name]
        plan = json.loads(wphx.run(*arguments, "--dry-run", "--json", folder=root))
        assert (plan["operation"], plan["kind"], plan["projectId"]) == (f"init-{kind}", kind, name), plan
        assert not list(root.iterdir())
        made = wphx.run(*arguments, folder=root)
        assert f"Made the {kind} project {name} in this folder" in made and f"dist/{name}.zip" in made, made
        entry = root / "src" / name.replace("-", "/") / "Site.hx"
        assert f"WordPress.{kind}(" in entry.read_text() and (root / "AGENTS.md").is_file()
    selected = wphx.folder / "Reader's Press"
    selected.mkdir()
    made = wphx.run("init", "theme", "reader-press", "--project", selected.name)
    if os.name == "nt":
        assert "  Set-Location -LiteralPath 'Reader''s Press'" in made, made
    else:
        enter = next(line for line in made.splitlines() if line.startswith("  cd "))
        assert shlex.split(enter) == ["cd", selected.name], made
    empty = wphx.folder / "unused"
    empty.mkdir()
    for args in (["init"], ["init", "old-name"], ["init", "theme", "one", "two"], ["init", "site"], ["new", "site", "my-site"]):
        error = wphx.run(*args, folder=empty, status=2)
        assert "plugin" in error and "theme" in error, error
        assert not list(empty.iterdir()), args


def check_init_boundaries(wphx: Wphx) -> None:
    """Do not prune pre-existing editor files, even when the development tools are installed."""
    for kind in ("plugin", "theme"):
        folder = wphx.folder / f"owned-{kind}"
        note = folder / ".wphx/runtime/ide/api/notes.txt"
        note.parent.mkdir(parents=True)
        note.write_bytes(b"mine\n")
        before = set(folder.rglob("*"))
        for options in (["--dry-run"], []):
            error = wphx.run("init", kind, *options, folder=folder, status=2)
            assert ".wphx/runtime/ide" in error, error
            assert set(folder.rglob("*")) == before and note.read_bytes() == b"mine\n"


def check_sdk_prefix(wphx: Wphx) -> None:
    """Keep the WordPress slug while avoiding the package trees protected by the SDK."""
    for kind, slug, package in (
        ("plugin", "wordpresshx-demo", "wordpresshx_site/demo"),
        ("theme", "wordpresshx-blog", "wordpresshx_site/blog"),
        ("theme", "haxe-blog", "haxe_site/blog"),
        ("theme", "wordpress-hx-demo", "wordpress_site/hx/demo"),
    ):
        inferred = slug in ("wordpresshx-demo", "haxe-blog")
        folder = wphx.folder / (slug if inferred else f"explicit-{slug}")
        settings = folder / ".vscode/settings.json"
        settings.parent.mkdir(parents=True)
        original = b'{"editor.tabSize": 4}\n'
        settings.write_bytes(original)
        name = [] if inferred else [slug]
        wphx.run("init", kind, *name, folder=folder)
        assert (folder / "src" / package / "Site.hx").is_file()
        assert settings.read_bytes() == original
        readme = (folder / "README.md").read_text()
        block = re.search(r"```json\n(.*?)\n```", readme, re.DOTALL)
        assert block, readme
        example = json.loads(block.group(1))
        configurations = example["haxe.configurations"]
        assert configurations[-1]["files"] == ["**/*.hx"]
        lanes = ["editor", "markup"] if kind == "plugin" else ["markup"]
        assert [item["files"] for item in configurations[:-1]] == [[f"src/{package}/{lane}/**/*.hx"] for lane in lanes]
        wphx.run("build", folder=folder)
        assert settings.read_bytes() == original
        for item in configurations:
            assert (folder / item["args"][0]).is_file()
        with zipfile.ZipFile(folder / "dist" / f"{slug}.zip") as archive:
            filename = f"{slug}.php" if kind == "plugin" else "style.css"
            entry = archive.read(f"{slug}/{filename}")
            assert entry, archive.namelist()
            if slug == "wordpress-hx-demo":
                assert readme.startswith("# WordPress Hx Demo\n")
                assert b"Theme Name: WordPress Hx Demo" in entry
                assert b"Text Domain: wordpress-hx-demo" in entry

    for slug, entry in (("wordpress-hxx", "wordpress.hxx.Site"), ("haxelib-blog", "haxelib.blog.Site")):
        plan = json.loads(wphx.run("init", "theme", slug, "--dry-run", "--json"))
        assert plan["entryPoint"] == entry, plan


def check_names(wphx: Wphx) -> None:
    """The name of a new project is taken, or is no name, or a file is in the way: the message names it, and nothing changes."""
    taken = wphx.run("new", "plugin", "quiet-shop", status=2)
    assert "there is already something named quiet-shop" in taken and "fix: Choose another name, or move what is there" in taken, taken
    assert "this cannot be the name of a project: Quiet_Shop" in wphx.run("new", "plugin", "Quiet_Shop", status=2)
    folder = wphx.folder / "My Shop"
    folder.mkdir()
    unnamed = wphx.run("init", "plugin", folder=folder, status=2)
    assert "this folder's name cannot be the name of a project: My Shop" in unnamed and "Give the project a name: `wphx init plugin recipe-cards`." in unnamed, unnamed
    (folder / "README.md").write_text("mine\n")
    in_the_way = wphx.run("init", "theme", "my-shop", folder=folder, status=2)
    assert "there is already a file README.md, which `wphx init` would write" in in_the_way and "fix: Move the file, or use another folder" in in_the_way, in_the_way
    assert [(path.name, path.read_text()) for path in folder.iterdir()] == [("README.md", "mine\n")]


def check_reference(wphx: Wphx) -> None:
    """With --json, an error that `wphx doctor` cannot help with does not send its reader there."""
    events = [json.loads(line) for line in wphx.run("check", "--json", status=2).splitlines() if line.startswith("{")]
    diagnostics = [event["payload"].get("diagnostic") for event in events]
    assert diagnostics and all(d["reference"].endswith("README.md#exit-statuses") for d in diagnostics if d), diagnostics


def check_windows(wphx: Wphx) -> None:
    """On Windows `wphx setup` says what to do before it downloads anything. The test tells wphx that it runs there."""
    (wphx.folder / "windows.cjs").write_text('Object.defineProperty(process, "platform", {value: "win32"});\n')
    command = ["node", "--require", str(wphx.folder / "windows.cjs"), str(wphx.entry), "setup"]
    result = subprocess.run(command, cwd=wphx.folder, capture_output=True, text=True, check=False, timeout=120)
    assert result.returncode == 6 and "WPHX1202 [setup]: wphx does not build on Windows itself yet" in result.stderr, result.stderr
    assert "fix: Use WSL 2" in result.stderr and not result.stdout, result.stdout + result.stderr


def check_closed_output(wphx: Wphx) -> None:
    """`wphx ... | head -1`: the reader ends early, and the command goes on without an error."""
    for name, stream in (("early-reader", "stdout"), ("early-error-reader", "stderr")):
        read, write = os.pipe()
        os.close(read)
        streams = {"stdout": subprocess.PIPE, "stderr": subprocess.PIPE, stream: write}
        arguments = ["new", "plugin", name] if stream == "stdout" else ["chek"]
        result = subprocess.run(["node", str(wphx.entry), *arguments], cwd=wphx.folder, text=True, check=False, timeout=120, **streams)
        os.close(write)
        assert not result.stdout and not result.stderr, result.stderr or result.stdout
        assert result.returncode == (0 if stream == "stdout" else 2), result.returncode
    assert (wphx.folder / "early-reader/package.json").is_file()


def check_configuration_error(wphx: Wphx) -> None:
    """A fault in the setup stops `wphx doctor` too, so the fix must not send the author there."""
    project = wphx.folder / "quiet-shop"
    config = project / "wordpress-hx.json"
    before = config.read_text()
    config.write_text(before.replace('"src"', '"src",\n      "shared"'))
    for command in ("check", "doctor"):
        error = wphx.fails(command, "--project", str(project))
        assert "WPHX1006" in error and "fix: Correct the file that the message is about" in error and "wphx doctor" not in error, error
    config.write_text(before)


def check_lock(wphx: Wphx) -> None:
    """A changed wordpress-hx.json, or a lock from another wphx, stops every command until `wphx lock` accepts it."""
    project = wphx.folder / "quiet-shop"
    config, lock, hxml = (project / name for name in ("wordpress-hx.json", ".wphx/project.lock.json", ".wphx/bootstrap/project.hxml"))
    first = lock.read_bytes()

    def refused(message: str, *commands: str) -> None:
        before = {path: path.read_bytes() for path in project.rglob("*") if path.is_file()}
        for command in commands or ("check",):
            error = wphx.run(command, folder=project, status=3)
            assert "WPHX1019" in error and message in error and "fix: Run `wphx lock`" in error, error
        assert before == {path: path.read_bytes() for path in project.rglob("*") if path.is_file()}, "a refused command wrote a file"

    def update(*wrote: str) -> str:
        output = wphx.run("lock", folder=project)
        assert re.findall(r"^Wrote (.*)$", output, re.MULTILINE) == list(wrote), output
        state = lock.read_bytes(), hxml.read_bytes()
        assert wphx.run("lock", "--project", str(project)) == "The project lock is up to date.\n"
        assert state == (lock.read_bytes(), hxml.read_bytes())
        return output

    update()
    (project / "shared").mkdir()
    (project / "shared/Greeting.hx").write_text('class Greeting {\n\tpublic static inline final TEXT = "Hello";\n}\n')
    config.write_text(config.read_text().replace('"src"', '"shared",\n      "src"', 1))
    refused("wordpress-hx.json changed after the project lock was written", "check", "build", "doctor", "test")
    update(".wphx/project.lock.json", ".wphx/bootstrap/project.hxml")
    assert "-cp shared\n" in hxml.read_text()
    second = lock.read_bytes()
    assert second != first
    wphx.run("check", folder=project)

    # A project that moves to another wphx: the author sees which tools change.
    genes = next(tool["version"] for tool in json.loads(second)["components"] if tool["id"] == "compiler.genes")
    lock.write_bytes(second.replace(f'"version":"{genes}"'.encode(), b'"version":"1.0.0"'))
    refused(f"the project lock names other tools than this wphx has: compiler.genes 1.0.0, now {genes}")
    assert f"  compiler.genes 1.0.0, now {genes}\n" in update(".wphx/project.lock.json")
    lock.write_bytes(second.replace(b'"cliVersion":"', b'"cliVersion":"9.'))
    refused("wphx 9.")
    update(".wphx/project.lock.json")

    # A lock with a merge conflict in it, an edited one and a missing one need no copy from version control.
    for damaged, message in (
        (b"<<<<<<< ours\n" + second, "the project lock is damaged"),
        (second.replace(b'"lifecycleScriptsAllowed":false', b'"lifecycleScriptsAllowed":true'), "the project lock is not as wphx writes it"),
        (None, "the project lock is missing"),
    ):
        lock.unlink()
        if damaged is not None:
            lock.write_bytes(damaged)
        refused(message)
        update(".wphx/project.lock.json")
        assert lock.read_bytes() == second
    hxml.write_text(hxml.read_text() + "-D by-hand\n")
    assert "fix: Run `wphx lock`" in wphx.fails("check", "--project", str(project))
    update(".wphx/bootstrap/project.hxml")

    config.write_text(config.read_text().replace("wp70-release", "wp99-release"))
    assert "project profile.id must equal wp70-release" in wphx.run("lock", folder=project, status=3)
    assert lock.read_bytes() == second
    assert "Did you mean `--project`?" in wphx.run("lock", "--projet", ".", folder=project, status=2)


def main() -> int:
    entry = Path(sys.argv[1] if len(sys.argv) > 1 else PACKAGE / "build/wphx.js").resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-command-line-") as raw:
        wphx = Wphx(entry, Path(raw).resolve())
        check_help(wphx)
        check_mistakes(wphx)
        check_new(wphx)
        check_init(wphx)
        check_init_boundaries(wphx)
        check_sdk_prefix(wphx)
        check_names(wphx)
        check_reference(wphx)
        check_windows(wphx)
        check_closed_output(wphx)
        check_configuration_error(wphx)
        check_lock(wphx)
    print("the help, the errors about a command line, the output of wphx new, wphx init and wphx lock are right")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
