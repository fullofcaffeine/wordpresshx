#!/usr/bin/env python3
"""Delete and change what `wphx build` wrote, as a person does, and check that the next command gets the project out of it.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-changed-output.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs this script in the `haxe (cli)` job.

A deleted file is written again. A changed file is never overwritten or deleted: the command names it, and the test then
does what the fix says. The expected bytes are those of the first build.

Two wphx in one project, such as `wphx dev` and a `wphx build`, take turns. The test stops one with SIGSTOP in the middle
of its write, starts others, and lets it go on.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PACKAGE = Path(__file__).resolve().parent.parent
SLUG = "changed-output"
ZIP = f"dist/{SLUG}.zip"
PHP = f"build/wordpress/{SLUG}/{SLUG}.php"
RECORD = "build/wordpress/_GeneratedFiles.json"
LOCK = "build/wordpress/.wphx-transactions/lock"
JOURNAL = "build/wordpress/.wphx-transactions/journal.json"
CHANGED = f"a built file was changed by hand: {PHP}"
SITE = "src/changed/output/Site.hx"


class Project:
    def __init__(self, entry: Path, folder: Path) -> None:
        self.entry = entry
        self.root = folder / SLUG
        self.run("new", "plugin", SLUG, folder=folder)
        self.run("build")
        self.first = self.output()
        assert {ZIP, PHP} <= set(self.first), sorted(self.first)

    def run(self, *arguments: str, status: int = 0, folder: Path | None = None) -> str:
        result = subprocess.run(["node", str(self.entry), *arguments], cwd=folder or self.root, capture_output=True, text=True, check=False, timeout=300)
        output = result.stdout + result.stderr
        assert result.returncode == status, f"wphx {' '.join(arguments)} exited {result.returncode}, not {status}:\n{output}"
        return output

    def start(self, *arguments: str) -> subprocess.Popen[str]:
        return subprocess.Popen(["node", str(self.entry), *arguments], cwd=self.root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def stopped_build(self, description: str) -> subprocess.Popen[str]:
        """A build of a changed plugin that is stopped in the middle of its write."""
        site = self.root / SITE
        site.write_text(f'package changed.output;\n\nimport wordpresshx.WordPress;\n\nfinal class Site {{\n\tpublic static final definition = WordPress.plugin({{description: "{description}"}});\n}}\n')
        build = self.start("build")
        while not (self.root / JOURNAL).exists():
            assert build.poll() is None, f"the build ended before the test saw its write:\n{build.communicate()[0]}"
            time.sleep(0.001)
        build.send_signal(signal.SIGSTOP)
        return build

    def output(self) -> dict[str, bytes]:
        """Every file below build/ and dist/, by its path."""
        return {
            path.relative_to(self.root).as_posix(): path.read_bytes()
            for name in ("build", "dist")
            for path in (self.root / name).rglob("*")
            if path.is_file()
        }

    def builds_the_same(self, after: str) -> None:
        self.run("build")
        now = self.output()
        different = sorted(path for path in now.keys() | self.first.keys() if now.get(path) != self.first.get(path))
        assert not different, f"after {after}, a build does not give the files of the first build: {different}"


def check_deleted(project: Project) -> None:
    shutil.rmtree(project.root / "dist")
    without = project.output()
    project.run("doctor")
    project.run("check")
    assert project.output() == without, "wphx check changed the built files"
    project.builds_the_same("deleting dist/")

    (project.root / PHP).unlink()
    project.builds_the_same("deleting one built file")

    shutil.rmtree(project.root / "dist")
    project.run("clean")
    left = [path for path in project.output() if not path.endswith("_GeneratedFiles.json")]
    assert not left, f"wphx clean left {left}"
    project.builds_the_same("deleting dist/, then wphx clean")


def check_changed(project: Project) -> None:
    """A changed file stays as it is, also when another file is gone."""
    mine = project.first[PHP] + b"// my change\n"
    (project.root / PHP).write_bytes(mine)
    (project.root / ZIP).unlink()
    for command in ("build", "check", "doctor", "clean"):
        output = project.run(command, status=3)
        assert CHANGED in output, f"wphx {command} does not name the changed file:\n{output}"
        assert "delete the" in output, f"wphx {command} does not say how to go on:\n{output}"
        assert (project.root / PHP).read_bytes() == mine, f"wphx {command} changed the file"
    (project.root / PHP).unlink()
    project.run("clean")
    project.builds_the_same("deleting the changed file, as the fix says")

    # A link to nothing in place of a built file is a change, not a deleted file.
    (project.root / PHP).unlink()
    (project.root / PHP).symlink_to("nowhere.php")
    for command in ("doctor", "build", "clean"):
        project.run(command, status=3)
        assert (project.root / PHP).is_symlink(), f"wphx {command} changed the link"
    (project.root / PHP).unlink()
    project.builds_the_same("deleting the link")


def check_lock(project: Project) -> None:
    """A wphx that was stopped at the wrong moment leaves a lock. The message names it, and the fix is to delete it."""
    lock = project.root / LOCK
    lock.parent.mkdir()
    lock.write_text("left behind\n")
    for command in ("build", "clean", "check"):
        output = project.run(command, status=3)
        assert f"If none runs in this project, delete {LOCK}" in output, output
    # With a journal beside it, a write was interrupted. This one cannot be repaired, and no two messages send each other the reader.
    journal = lock.with_name("journal.json")
    journal.write_text("{}\n")
    assert "run `wphx build`: it repairs the built files first" in project.run("check", status=3)
    output = project.run("build", status=3)
    assert f"in `build/wordpress/` and `dist/`, with the folder {lock.parent.relative_to(project.root)}, and build again" in output, output
    journal.unlink()
    lock.unlink()
    project.builds_the_same("deleting the lock, as the fix says")

    # A ZIP of somebody else in a project that was built before: its record is there, so no message says that it was deleted.
    (project.root / ZIP).unlink()
    project.run("clean")
    (project.root / ZIP).parent.mkdir(exist_ok=True)
    (project.root / ZIP).write_bytes(b"mine")
    output = project.run("build", status=3)
    assert "Move or delete the file that wphx does not own" in output and "was deleted" not in output, output
    assert (project.root / ZIP).read_bytes() == b"mine"
    (project.root / ZIP).unlink()
    project.builds_the_same("moving the other ZIP away, as the fix says")


def check_deleted_record(project: Project) -> None:
    """The record of the built files is in build/, so without it wphx cannot know whose the others are."""
    for deleted in ("build", RECORD):
        path = project.root / deleted
        shutil.rmtree(path) if path.is_dir() else path.unlink()
        left = project.output()
        output = project.run("build", status=3)
        assert "WPHX3306" in output and f"the record of that build, {RECORD}, was deleted" in output, output
        assert "delete everything that it built in `build/wordpress/` and `dist/`" in output, output
        assert project.output() == left, "the build changed a file that it has no record of"
        for name in ("build", "dist"):
            shutil.rmtree(project.root / name, ignore_errors=True)
        project.builds_the_same(f"deleting {deleted}, then all that was built, as the fix says")


def check_two(project: Project) -> None:
    """A wphx waits for another one that writes the built files, and repairs what it left when it was killed."""
    source = (project.root / SITE).read_text()
    first = project.stopped_build("While others wait.")
    others = {name: project.start(name) for name in ("build", "check", "doctor")}
    time.sleep(5)
    done = [name for name, process in others.items() if process.poll() is not None]
    first.send_signal(signal.SIGCONT)
    for name, process in {"first build": first, **others}.items():
        output = process.communicate(timeout=300)[0]
        assert process.returncode == 0, f"{name} exited {process.returncode} beside another wphx:\n{output}"
    assert not done, f"these did not wait for the write: {done}"
    assert b"While others wait." in (project.root / PHP).read_bytes()

    killed = project.stopped_build("Never finished.")
    killed.kill()
    killed.communicate()
    (project.root / SITE).write_text(source)
    project.builds_the_same("killing a build in the middle of its write")


def start_blocked(project: Project, folder: Path) -> tuple[subprocess.Popen[str], int]:
    """`wphx doctor` in a copy of the project, whose lock names a process that runs and is no wphx: this one."""
    copy = folder / "blocked"
    shutil.copytree(project.root, copy, symlinks=True)
    status = copy.stat()
    lock = {"pid": os.getpid(), "projectDevice": status.st_dev, "projectInode": status.st_ino}
    lock |= {"schema": "wordpress-hx.ownership-lock.v1", "transactionId": "a" * 64}
    (copy / LOCK).parent.mkdir()
    (copy / LOCK).write_text(json.dumps(lock, separators=(",", ":"), sort_keys=True) + "\n")
    process = subprocess.Popen(["node", str(project.entry), "doctor"], cwd=copy, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    return process, os.getpid()


def check_blocked(process: subprocess.Popen[str], owner: int) -> None:
    output = process.communicate(timeout=120)[0]
    assert process.returncode == 3, f"wphx doctor exited {process.returncode}, not 3:\n{output}"
    assert f"process {owner} has the lock of the built files" in output, output
    assert "with the folder build/wordpress/.wphx-transactions, and build again" in output, output


def main() -> None:
    entry = Path(sys.argv[1] if len(sys.argv) > 1 else PACKAGE / "build/wphx.js").resolve()
    with tempfile.TemporaryDirectory(prefix="wphx-changed-output-") as folder:
        project = Project(entry, Path(folder).resolve())
        # It waits for half a minute, so the other checks run meanwhile.
        blocked = start_blocked(project, Path(folder).resolve())
        check_two(project)
        check_deleted(project)
        check_changed(project)
        check_lock(project)
        check_deleted_record(project)
        check_blocked(*blocked)
    print("changed output checks passed: deleted files come back, changed files stay, and two wphx take turns")


if __name__ == "__main__":
    main()
