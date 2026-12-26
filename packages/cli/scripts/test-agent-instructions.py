#!/usr/bin/env python3
"""Check the AGENTS.md that `wphx new plugin` and `wphx new theme` write.

    python3 packages/cli/scripts/test-agent-instructions.py <wphx entry> [plugin|theme]...

The entry is a compiled wphx with `browser-sdk` and `php-quality` beside it,
such as packages/cli/build/wphx.js. CI runs this script as the `agents` lane
of scripts/scaffold/test-production.sh. Without a kind, it checks both.

AGENTS.md teaches a coding agent the commands and the API, so a wrong example
is worse than none. For each kind, the script makes a project with wphx and
reads the file that wphx wrote, never the template:

- it has at most MAX_WORDS words, code included, so that it fits beside a task;
- a plugin's file is a short core that names the pages of the guide, which
  wphx writes below GUIDE. The core names exactly the pages that are there,
  and the checks below read the core and the pages as one text. A build
  writes a page that is missing or changed again, and removes one that this
  wphx does not have;
- it has no placeholder left, and every `wphx` command in it is one that wphx
  accepts (run on a directory that does not exist, a known command fails for
  the directory, not for its name or options);
- every code block is either the JSON sample or a whole file whose first line
  names its path. The script writes these files into the project, over those
  of the scaffold. `wphx build` must build that project without a warning, and
  `wphx test` must pass its tests, a plugin's on each target that the file
  names. Nothing here repeats an example;
- a build does not type a module of the editor package that no block and no
  `editor` entry reaches, so a wrong example there would pass. Therefore
  Site.hx must name the module of each editor example;
- the JSON sample is what `wphx check --json` prints for the mistake below, so
  the field names, the code and the fix that the file shows are the real ones;
- after the build, AGENTS.md is byte for byte the file that was there before,
  with a line that its owner added, and the ZIP does not hold it.

A site has no AGENTS.md: it has no API to teach yet.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

# Of AGENTS.md, and of a plugin's AGENTS.md with every page of the guide. A word is about 1.7 model tokens in the core.
MAX_WORDS = {"plugin": 750, "theme": 3000}
MAX_WORDS_WITH_GUIDE = 3300
GUIDE = ".wphx/runtime/ide/guide/plugin"
PAGE = re.compile(r"^\| `(\w+\.md)` \|", re.MULTILINE)
# `list` is a word that PHP reserves, so the classes of the package agent.list have another name in PHP.
SLUG = "agent-list"
BLOCK = re.compile(r"^```(\w*)\n(.*?)^```$", re.MULTILINE | re.DOTALL)
FILE_LINE = re.compile(r"(?:<\?php )?// ((?:src|test|assets)/[\w./-]+)\n")
COMMAND = re.compile(r"`(wphx [^`\n]+)`")
# The mistake behind each kind's JSON sample: (the text in Site.hx, the mistake).
MISTAKES = {
    "plugin": ('Rest.get("/tasks", Public, Tasks.list)', 'Rest.get("/tasks", Tasks.list)'),
    "theme": ("Templates.of(Archive, ArchiveView.render)", "Templates.of(Archiv, ArchiveView.render)"),
}

TESTS = {"plugin": ["test", "--targets", "interp,php,node"], "theme": ["test"]}


def run(entry: Path, arguments: list[str], cwd: Path, expected: int | None = 0) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(["node", str(entry), *arguments], cwd=cwd, text=True, capture_output=True, check=False)
    if expected is not None and result.returncode != expected:
        raise SystemExit(f"wphx {' '.join(arguments)} exited {result.returncode}, expected {expected}\n{result.stdout}{result.stderr}")
    return result


def events(result: subprocess.CompletedProcess[str]) -> list[dict]:
    return [json.loads(line) for line in result.stdout.splitlines()]


def diagnostics(result: subprocess.CompletedProcess[str]) -> list[dict]:
    return [event["payload"]["diagnostic"] for event in events(result) if event["event"] == "diagnostic"]


def check_commands(entry: Path, text: str, scratch: Path) -> None:
    commands = sorted(set(COMMAND.findall(text)))
    for needed in ("wphx check --json", "wphx test", "wphx build"):
        assert needed in commands, f"AGENTS.md does not name `{needed}`"
    for command in commands:
        arguments = command.replace("<name>", "some-name").split()[1:]
        result = run(entry, [*arguments, "--project", str(scratch / "missing")], scratch, None)
        output = result.stdout + result.stderr
        assert result.returncode != 0, f"`{command}` found a project in a missing directory"
        # WPHX0001 and WPHX3001 are the usage errors: an unknown command, kind or option.
        assert "WPHX" in output and "WPHX0001" not in output and "WPHX3001" not in output, f"`{command}`: {output}"


def examples(text: str) -> tuple[dict[str, str], dict]:
    """The files that the code blocks hold, by path, and the JSON sample."""
    files: dict[str, str] = {}
    samples: list[dict] = []
    assert text.count("```") == 2 * len(BLOCK.findall(text)), "a code block is not closed, or is inside a list"
    for language, body in BLOCK.findall(text):
        if language == "json":
            samples.append(json.loads(body))
            continue
        path = FILE_LINE.match(body)
        assert path is not None, f"a code block does not start with the path of its file, so nothing would compile it:\n{body}"
        assert path[1] not in files, f"two code blocks are {path[1]}"
        files[path[1]] = body
    assert len(samples) == 1, "AGENTS.md needs one JSON sample"
    return files, samples[0]


def check_editor_examples_are_reached(files: dict[str, str]) -> None:
    site = next(source for path, source in files.items() if path.endswith("/Site.hx"))
    for path in files:
        if "/editor/" in path:
            module = Path(path).stem
            assert re.search(rf"\b{module}\b", site), f"Site.hx does not name {module}, so no build would compile {path}"


def check_kind(entry: Path, kind: str, scratch: Path) -> None:
    started = time.monotonic()
    run(entry, ["new", kind, SLUG, "--project", str(scratch)], scratch)
    project = scratch / SLUG
    instructions = project / "AGENTS.md"
    assert instructions.is_file(), f"wphx new {kind} wrote no AGENTS.md"
    text = instructions.read_text(encoding="utf-8")
    words = len(text.split())
    assert words <= MAX_WORDS[kind], f"the {kind}'s AGENTS.md has {words} words, more than {MAX_WORDS[kind]}"
    core = text
    guide = project / GUIDE
    pages = {page.name: page.read_text(encoding="utf-8") for page in sorted(guide.iterdir())}
    if kind == "plugin":
        assert GUIDE in core, f"AGENTS.md does not say where {GUIDE} is"
        assert sorted(PAGE.findall(core)) == list(pages), f"AGENTS.md names {PAGE.findall(core)}, and wphx wrote {list(pages)}"
        text = "\n".join([core, *pages.values()])
        words = len(text.split())
        assert words <= MAX_WORDS_WITH_GUIDE, f"AGENTS.md and the guide have {words} words, more than {MAX_WORDS_WITH_GUIDE}"
    assert "{{" not in text, f"the {kind}'s AGENTS.md has a placeholder left"
    check_commands(entry, text, scratch)

    files, sample = examples(text)
    check_editor_examples_are_reached(files)
    for path, source in files.items():
        target = project / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(source, encoding="utf-8")

    site = project / "src/agent/list/Site.hx"
    source = site.read_text(encoding="utf-8")
    right, wrong = MISTAKES[kind]
    assert source.count(right) == 1, f"the {kind}'s Site.hx no longer has {right}"
    site.write_text(source.replace(right, wrong), encoding="utf-8")
    reported = diagnostics(run(entry, ["check", "--json"], project, None))
    assert len(reported) == 1, reported
    shown = {name: reported[0].get(name) for name in sample}
    if shown != sample:
        raise SystemExit(f"the {kind}'s JSON sample is not what wphx prints; it prints\n{json.dumps(reported[0], indent=2)}")
    site.write_text(source, encoding="utf-8")

    owned = core + "\nA line that the owner of the project added.\n"
    instructions.write_text(owned, encoding="utf-8")
    (guide / "blocks.md").unlink()
    (guide / "haxe.md").write_text("changed", encoding="utf-8")
    (guide / "retired.md").write_text("a page of another wphx", encoding="utf-8")
    built = run(entry, ["build", "--json"], project, None)
    assert built.returncode == 0 and not diagnostics(built), json.dumps(diagnostics(built), indent=2) + built.stderr
    assert {page.name: page.read_text(encoding="utf-8") for page in guide.iterdir()} == pages, "wphx build did not restore the guide"
    tested = run(entry, TESTS[kind], project)
    tests = sum(path.startswith("test/") for path in files)
    targets = 3 if kind == "plugin" else 1
    assert tests > 0 and tested.stdout.splitlines().count(f"{tests + 1} passed, 0 failed") == targets, tested.stdout
    assert instructions.read_text(encoding="utf-8") == owned, "wphx changed the owner's AGENTS.md"
    with zipfile.ZipFile(project / f"dist/{SLUG}.zip") as archive:
        assert not [name for name in archive.namelist() if name.endswith("AGENTS.md")], "the ZIP holds AGENTS.md"
    print(f"{kind}: {words} words, {len(files)} example files built and tested in {time.monotonic() - started:.0f} s")


def main() -> None:
    if len(sys.argv) < 2 or not set(sys.argv[2:]) <= set(MISTAKES):
        raise SystemExit("usage: test-agent-instructions.py <wphx entry> [plugin|theme]...")
    entry = Path(sys.argv[1]).resolve()
    for kind in sys.argv[2:] or MISTAKES:
        with tempfile.TemporaryDirectory(prefix="wordpresshx-agent-instructions-") as directory:
            check_kind(entry, kind, Path(directory).resolve())


if __name__ == "__main__":
    main()
