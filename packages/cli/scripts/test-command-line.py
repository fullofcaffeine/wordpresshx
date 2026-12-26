#!/usr/bin/env python3
"""Check what wphx says about its own commands: the help, a mistyped command line, and the output of `wphx new`.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-command-line.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs this script in the `haxe (cli)` job.

The help and the option parsers are separate code, so the test holds them together: every option that a help page
shows is one that its command accepts, and `wphx --help` names every command that the test knows.
"""

from __future__ import annotations

import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parent.parent
COMMANDS = ("setup", "new", "init", "dev", "check", "test", "build", "doctor", "trace", "inspect", "clean", "generated-output")
# A complete command line for each command, so that an error is about the option under test and nothing else.
WHOLE = {"new": ["plugin", "shop"], "trace": ["error.txt"], "generated-output": ["enable", "--root", "wordpress"]}
# Parts of a page that are not in `wphx --help`: `init` only makes a site project, which builds nothing yet.
NOT_LISTED = {"init"}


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
    listed = set(re.findall(r"^  ([a-z-]+)", overview, re.MULTILINE))
    assert listed == set(COMMANDS) - NOT_LISTED, listed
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


def main() -> int:
    entry = Path(sys.argv[1] if len(sys.argv) > 1 else PACKAGE / "build/wphx.js").resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-command-line-") as raw:
        wphx = Wphx(entry, Path(raw).resolve())
        check_help(wphx)
        check_mistakes(wphx)
        check_new(wphx)
        check_configuration_error(wphx)
    print("the help, the errors about a command line and the output of wphx new are right")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
