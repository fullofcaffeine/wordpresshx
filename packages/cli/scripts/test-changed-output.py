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

import hashlib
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
REPAIR = "build/wordpress/.wphx-transactions/repair"
CHANGED = f"a built file was changed by hand: {PHP}"
SITE = "src/changed/output/Site.hx"


class Started:
    """A wphx that runs beside the test."""

    def __init__(self, command: list[str], folder: Path, zone: str | None = None) -> None:
        self.log = tempfile.TemporaryFile("w+")
        environment = os.environ | ({"TZ": zone} if zone else {})
        self.process = subprocess.Popen(command, cwd=folder, stdout=self.log, stderr=subprocess.STDOUT, env=environment)

    def output(self) -> str:
        self.log.seek(0)
        return self.log.read()

    def waits_for(self, other: Started, name: str) -> None:
        end = time.monotonic() + 120
        while f"waiting for process {other.process.pid}, which writes the built files" not in self.output():
            assert self.process.poll() is None and time.monotonic() < end, f"{name} did not wait for the write of the other wphx:\n{self.output()}"
            time.sleep(0.1)

    def passes(self, name: str) -> None:
        status = self.process.wait(timeout=300)
        assert status == 0, f"{name} exited {status} beside another wphx:\n{self.output()}"


class Project:
    def __init__(self, entry: Path, folder: Path, kind: str = "plugin") -> None:
        self.entry = entry
        self.root = folder / SLUG
        folder.mkdir(exist_ok=True)
        self.run("new", kind, SLUG, folder=folder)
        self.run("build")
        self.first = self.output()
        assert ZIP in self.first, sorted(self.first)

    def run(self, *arguments: str, status: int = 0, folder: Path | None = None) -> str:
        result = subprocess.run(["node", str(self.entry), *arguments], cwd=folder or self.root, capture_output=True, text=True, check=False, timeout=300)
        output = result.stdout + result.stderr
        assert result.returncode == status, f"wphx {' '.join(arguments)} exited {result.returncode}, not {status}:\n{output}"
        return output

    def start(self, *arguments: str, zone: str | None = None) -> Started:
        return Started(["node", str(self.entry), *arguments], self.root, zone)

    def stopped_build(self, description: str) -> Started:
        """A build of a changed plugin that is stopped in the middle of its write."""
        for attempt in range(5):
            (self.root / SITE).write_text(
                "package changed.output;\n\nimport wordpresshx.WordPress;\n\nfinal class Site {\n"
                f'\tpublic static final definition = WordPress.plugin({{description: "{description}{" Again." * attempt}"}});\n}}\n'
            )
            build = self.start("build")
            while not (self.root / JOURNAL).exists() and build.process.poll() is None:
                time.sleep(0.001)
            if build.process.poll() is None:
                build.process.send_signal(signal.SIGSTOP)
                # On a busy computer the signal can come after the end of the write.
                if (self.root / JOURNAL).exists():
                    return build
                build.process.send_signal(signal.SIGCONT)
            build.passes("the build")
        raise AssertionError("no build was stopped in the middle of its write")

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


def check_changed_templates(project: Project) -> None:
    """In a theme, a template and a class of the markup package are built files like any other. The message names each one."""
    theme = f"build/wordpress/{SLUG}"
    classes = [path for path in project.first if path.startswith(f"{theme}/includes/markup/modules/") and path.endswith(".php")]
    assert classes, sorted(project.first)
    for path in (f"{theme}/index.php", classes[0]):
        mine = project.first[path] + b"// my change\n"
        (project.root / path).write_bytes(mine)
        for command in ("build", "clean"):
            output = project.run(command, status=3)
            assert f"a built file was changed by hand: {path}" in output, f"wphx {command} does not name the changed file:\n{output}"
            assert (project.root / path).read_bytes() == mine, f"wphx {command} changed the file"
        (project.root / path).unlink()
        project.builds_the_same(f"deleting the changed {path}")


def check_lock(project: Project) -> None:
    """A damaged lock does not say whose it is. The message names it, and the fix is to delete it."""
    lock = project.root / LOCK
    lock.parent.mkdir()
    lock.write_text("left behind\n")
    for command in ("build", "clean"):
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
    """A wphx waits for another one that writes the built files. What a killed one left is repaired, by one wphx at a time."""
    source = (project.root / SITE).read_text()
    first = project.stopped_build("While others wait.")
    machine = project.start("check", "--json")
    # In a time zone far from the first one, its start must not look later than its lock.
    others = {f"wphx {name}": project.start(name, zone="Pacific/Kiritimati") for name in ("build", "check", "doctor")}
    for name, other in others.items():
        other.waits_for(first, name)
    first.process.send_signal(signal.SIGCONT)
    for name, started in {"the first build": first, **others}.items():
        started.passes(name)
    assert b"While others wait." in (project.root / PHP).read_bytes()
    machine.passes("wphx check --json")
    for line in machine.output().splitlines():
        json.loads(line)

    killed = project.stopped_build("Never finished.")
    killed.process.kill()
    killed.process.wait()
    (project.root / SITE).write_text(source)
    both = [project.start("build") for _ in range(2)]
    for started in both:
        started.passes("a build after a killed one, with another build beside it,")
    project.builds_the_same("killing a build in the middle of its write")


def write_lock(project: Path, path: str, pid: int) -> None:
    status = project.stat()
    lock = {"pid": pid, "projectDevice": status.st_dev, "projectInode": status.st_ino}
    lock |= {"schema": "wordpress-hx.ownership-lock.v1", "transactionId": hashlib.sha256(f"{path} {pid}".encode()).hexdigest()}
    (project / path).parent.mkdir(exist_ok=True)
    (project / path).write_text(json.dumps(lock, separators=(",", ":"), sort_keys=True) + "\n")


def check_stopped(project: Project) -> None:
    """A wphx that was stopped before it changed a file leaves a lock. The next build removes it, also when its number belongs to another program now."""
    ended = subprocess.Popen(["true"])
    ended.wait()
    write_lock(project.root, LOCK, ended.pid)
    assert "run `wphx build`: it repairs the built files first" in project.run("check", status=3)
    project.builds_the_same("a lock of a stopped wphx")
    # This process runs, but it started after the lock was written.
    write_lock(project.root, LOCK, os.getpid())
    os.utime(project.root / LOCK, (1_000_000_000, 1_000_000_000))
    started = time.monotonic()
    project.run("clean")
    assert time.monotonic() - started < 25, "wphx waited for a program that is no wphx"
    project.builds_the_same("a lock whose number belongs to another program")

    # A wphx that was stopped while it repaired: the fix is to delete its lock.
    write_lock(project.root, REPAIR, ended.pid)
    output = project.run("build", status=3)
    assert f"delete {REPAIR} and run `wphx build`" in output, output
    (project.root / REPAIR).unlink()
    project.builds_the_same("deleting the lock of the repair, as the fix says")


def start_blocked(project: Project, folder: Path) -> Started:
    """`wphx doctor` in a copy of the project, whose lock names a process that does not end: this one."""
    copy = folder / "blocked"
    shutil.copytree(project.root, copy, symlinks=True)
    write_lock(copy, LOCK, os.getpid())
    return Started(["node", str(project.entry), "doctor"], copy)


def check_blocked(blocked: Started) -> None:
    status = blocked.process.wait(timeout=120)
    output = blocked.output()
    assert status == 3, f"wphx doctor exited {status}, not 3:\n{output}"
    assert f"process {os.getpid()} has the lock of the built files" in output, output
    assert "with the folder build/wordpress/.wphx-transactions, and build again" in output, output


def main() -> None:
    entry = Path(sys.argv[1] if len(sys.argv) > 1 else PACKAGE / "build/wphx.js").resolve()
    with tempfile.TemporaryDirectory(prefix="wphx-changed-output-") as folder:
        project = Project(entry, Path(folder).resolve())
        # It waits for half a minute, so the other checks run meanwhile.
        blocked = start_blocked(project, Path(folder).resolve())
        check_two(project)
        check_stopped(project)
        check_deleted(project)
        check_changed(project)
        check_lock(project)
        check_deleted_record(project)
        check_changed_templates(Project(entry, Path(folder).resolve() / "themes", "theme"))
        check_blocked(blocked)
    print("changed output checks passed: deleted files come back, changed files stay, and two wphx take turns")


if __name__ == "__main__":
    main()
