#!/usr/bin/env python3
"""Time the builds of Recipe Cards and of its hand-written twin.

    python3 benchmarks/measure-build-times.py <wphx.js> <built twin folder> [--samples 5]

benchmarks/measure-costs.sh --builds makes both arguments (the second with
benchmarks/build-twin.sh) and runs it. Dependencies are already installed.
Samples of the two sides alternate, so a slow minute of the machine reaches
both.

- Clean build: `wphx build` in a new copy of the benchmark's Haxe project
  (benchmarks/copy-haxe-project.sh), and
  `wp-scripts build` with `wp-scripts plugin-zip` in the twin, without earlier
  output or caches. Each writes the plugin folder and its ZIP. They do not do
  the same work: `wphx build` also types all the code and runs PHPStan and the
  WordPress Coding Standards on the PHP it writes, which the twin's build does
  not. The time of that quality step is shown.
- After one edit: from saving a source file until `wphx dev` publishes the
  plugin, and until `wp-scripts start` has written the changed script. The
  twin's PHP in includes/ needs no build (a render.php is copied). `wphx dev` runs the PHP quality step after it has
  published, and each sample waits for it to end, so it is not in the time.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "packages/cli/scripts"))
warm_server = import_module("test-warm-server")

EDITOR_TEXT = "Show one more"


def copy_project(destination: Path) -> Path:
    subprocess.run(["bash", str(ROOT / "benchmarks/copy-haxe-project.sh"), str(destination)], check=True)
    return destination


def edit(path: Path, old: str, new: str) -> float:
    text = path.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"{path} holds {old!r} {text.count(old)} times, not once")
    path.write_text(text.replace(old, new), encoding="utf-8")
    return time.monotonic()


def clean_haxe(wphx: list[str], project: Path) -> tuple[float, float]:
    """The seconds of a first `wphx build`, and of its PHP quality step."""
    started = time.monotonic()
    stage: dict[str, float] = {}
    process = subprocess.Popen(wphx + ["build", "--json"], cwd=project, text=True, stdout=subprocess.PIPE)
    assert process.stdout is not None
    output = []
    for line in process.stdout:
        output.append(line)
        event = json.loads(line)
        if event.get("stage") == "format-and-static-check":
            stage[event["event"]] = time.monotonic()
    if process.wait() != 0:
        raise SystemExit("wphx build failed:\n" + "".join(output[-20:]))
    return time.monotonic() - started, stage["stage-completed"] - stage["stage-started"]


def clean_twin(twin: Path) -> float:
    for left in ("build", "node_modules/.cache"):
        shutil.rmtree(twin / left, ignore_errors=True)
    (twin / "recipe-cards.zip").unlink(missing_ok=True)
    scripts = str(twin / "node_modules/.bin/wp-scripts")
    started = time.monotonic()
    for command in (["build", "--webpack-copy-php"], ["plugin-zip"]):
        subprocess.run([scripts, *command], cwd=twin, check=True, stdout=subprocess.DEVNULL)
    seconds = time.monotonic() - started
    if not (twin / "recipe-cards.zip").is_file():
        raise SystemExit("the twin's build wrote no ZIP")
    return seconds


def wait_for_text(path: Path, text: str) -> float:
    deadline = time.monotonic() + 120
    while time.monotonic() < deadline:
        if path.is_file() and text in path.read_text(encoding="utf-8"):
            return time.monotonic()
        time.sleep(0.005)
    raise SystemExit(f"wp-scripts start did not write {text!r} to {path} in 120 s")


def dev_edit(session, path: Path, old: str, new: str) -> float:
    """The seconds from a save to the publish, after which this waits for the PHP quality step that wphx dev runs next."""
    before = len(session.events)
    started = edit(path, old, new)
    outcome = session.settle(before)
    if session.events[outcome].get("event") != "build-published" or session.events[outcome]["payload"].get("reason") == "unchanged":
        raise SystemExit(f"wphx dev did not publish the edit of {path.name}: {session.events[outcome]}")
    seconds = session.arrivals[outcome] - started
    wait_for_quality(session, before)
    return seconds


def wait_for_quality(session, after: int) -> None:
    """Wait for the PHP quality step's result since event `after`. WPHX3401: it passed. An edit of the editor alone changes no PHP, and wphx dev reuses its last result."""
    session.wait_for(
        lambda value: (value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX3401")
        or (value.get("event") == "stage-completed" and value.get("stage") == "format-and-static-check" and "reused" in str(value["payload"].get("reason"))),
        after,
        timeout=300,
    )


def describe(values: list[float]) -> str:
    return f"{statistics.median(values):.1f} ({min(values):.1f} to {max(values):.1f})"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("wphx", type=Path)
    parser.add_argument("twin", type=Path)
    parser.add_argument("--samples", type=int, default=5)
    arguments = parser.parse_args()
    wphx = ["node", str(arguments.wphx.resolve())]
    twin = arguments.twin.resolve()
    clean: dict[str, list[float]] = {"haxe": [], "quality": [], "twin": []}
    edits: dict[str, list[float]] = {"server": [], "editor": [], "twin": []}

    with tempfile.TemporaryDirectory(prefix="wordpresshx-build-times-") as raw:
        scratch = Path(raw).resolve()
        for sample in range(arguments.samples):
            project = copy_project(scratch / f"clean-{sample}/recipe-cards")
            seconds, quality = clean_haxe(wphx, project)
            clean["haxe"].append(seconds)
            clean["quality"].append(quality)
            clean["twin"].append(clean_twin(twin))
            shutil.rmtree(project)

        project = copy_project(scratch / "dev/recipe-cards")
        kitchen = project / "src/recipe/cards/Kitchen.hx"
        haxe_editor = project / "src/recipe/cards/editor/LatestRecipesEditor.hx"
        twin_editor = twin / "src/latest-recipes/index.js"
        twin_script = twin / "build/latest-recipes/index.js"
        original = twin_editor.read_text(encoding="utf-8")
        session = warm_server.Session(wphx, project, dict(os.environ))
        watcher = subprocess.Popen(
            [str(twin / "node_modules/.bin/wp-scripts"), "start", "--webpack-copy-php"],
            cwd=twin,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        try:
            session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            wait_for_quality(session, 0)
            # The first edits only show that both watchers follow, and are not samples.
            for sample in range(arguments.samples + 1):
                old, new = (EDITOR_TEXT + (f" {number}" if number else "") for number in (sample, sample + 1))
                server = dev_edit(session, kitchen, f"FOOTER_LENGTH = {60 + sample};", f"FOOTER_LENGTH = {61 + sample};")
                editor = dev_edit(session, haxe_editor, f"{old}</Button>", f"{new}</Button>")
                started = edit(twin_editor, f"{old}\n", f"{new}\n")
                script = wait_for_text(twin_script, new) - started
                time.sleep(1)
                if sample:
                    edits["server"].append(server)
                    edits["editor"].append(editor)
                    edits["twin"].append(script)
        finally:
            session.stop()
            os.killpg(watcher.pid, signal.SIGTERM)
            watcher.wait(timeout=30)
            twin_editor.write_text(original, encoding="utf-8")

    print(f"## Build time, {arguments.samples} samples each, on {platform.platform()} with {os.cpu_count()} CPUs\n")
    print("| Seconds: median (lowest to highest) | Haxe | Twin |\n| --- | ---: | ---: |")
    print(f"| Clean build | {describe(clean['haxe'])} | {describe(clean['twin'])} |")
    print(f"| of it checking the generated PHP | {describe(clean['quality'])} | none |")
    print(f"| After an edit of server code | {describe(edits['server'])} | no build (`includes/`) |")
    print(f"| After an edit of an edit view | {describe(edits['editor'])} | {describe(edits['twin'])} |")


if __name__ == "__main__":
    main()
