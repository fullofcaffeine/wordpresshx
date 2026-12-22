#!/usr/bin/env python3
"""Check that Recipe Cards builds to the same bytes on Linux and on macOS.

    python3 scripts/examples/test-cross-platform-build.py record <directory> [<wphx.js>]
    python3 scripts/examples/test-cross-platform-build.py compare <directory> <directory>

The default wphx.js is packages/cli/build/wphx.js. CI runs `record` in the
jobs `cross-platform (ubuntu-24.04)` and `cross-platform (macos-15-intel)`
(both x86_64), each on Node 22.17.0 with the wphx that
`npm --prefix packages/cli run build` built on that machine. The job
`cross-platform (compare)` then runs `compare` on the two directories they
upload.

`record` copies the files Git tracks in examples/first-vertical to
<directory>/project, runs `wphx build` there, and writes
<directory>/manifest.json: the Git tree of the checkout (the source that was
built), the platform, the Node version, and the SHA-256 of every file under
build/ and dist/, the plugin ZIP among them. It refuses a checkout with
uncommitted changes or untracked files that Git does not ignore, because the
tree would then not name the source: wphx reads the SDK from this checkout.
It does not check that <wphx.js> was built from this tree; CI builds it in
the same job, and a local run must rebuild it after changing the SDK.

`compare` first checks its own rules on hand-written records. Then it requires
two records from two different platforms, which name the same Git tree, so
that builds of two different sources are never compared: in a pull request,
CI builds the merge of the branch with main, not the head of the branch, and
a digest from a local build of the branch is of another source. Last, every
file must have the same bytes. On a difference it names each file; the
uploaded directories hold both build trees for a byte diff.
"""

from __future__ import annotations

import json
import platform
import subprocess
import sys
from importlib import import_module
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPOSITORY / "scripts/examples"))
node_range = import_module("test-node-range")

PACKAGE = "dist/recipe-cards.zip"


def git(*arguments: str) -> str:
    return subprocess.run(["git", "-C", str(REPOSITORY), *arguments], text=True, capture_output=True, check=True).stdout


def record(directory: Path, executable: Path) -> None:
    changed = git("status", "--porcelain")
    if changed:
        raise SystemExit(f"the checkout has uncommitted changes or untracked files; commit or remove them first:\n{changed}")
    if directory.exists() and any(directory.iterdir()):
        raise SystemExit(f"{directory} is not empty")
    project = directory / "project"
    node_range.copy_example(project)
    result = subprocess.run(
        ["node", str(executable), "build"], cwd=project, text=True, capture_output=True, check=False, timeout=900
    )
    if result.returncode != 0:
        raise SystemExit(f"wphx build exited {result.returncode}:\n{result.stdout}{result.stderr}")
    files = node_range.hashes(project)
    if PACKAGE not in files:
        raise SystemExit(f"the build wrote no {PACKAGE}")
    manifest = {
        "source": git("rev-parse", "HEAD^{tree}").strip(),
        "platform": f"{platform.system()} {platform.machine()}",
        "node": node_range.node_version(None),
        "files": files,
    }
    (directory / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"✓ Recipe Cards built on {manifest['platform']}, Node {manifest['node']}: {len(files)} files")
    print(f"  source tree {manifest['source']}, ZIP sha256 {files[PACKAGE]}")


def load(directory: Path) -> dict:
    manifest = directory / "manifest.json"
    if not manifest.is_file():
        raise SystemExit(f"no record at {manifest}: the record step of that platform did not run or did not upload")
    return json.loads(manifest.read_text(encoding="utf-8"))


def differences(first: dict, second: dict) -> list[str]:
    """The failures of comparing two manifests, or none when they name the same source and the same bytes."""
    if first["platform"] == second["platform"]:
        return [f"both records are from {first['platform']}; nothing was compared"]
    if first["source"] != second["source"]:
        return [f"the builds are of different sources (Git trees {first['source']} and {second['source']}); nothing was compared"]
    failures = []
    if PACKAGE not in first["files"]:
        failures.append(f"the build on {first['platform']} wrote no {PACKAGE}")
    for name in sorted(set(first["files"]) | set(second["files"])):
        left, right = first["files"].get(name), second["files"].get(name)
        if left is None or right is None:
            failures.append(f"{name}: only on {first['platform'] if right is None else second['platform']}")
        elif left != right:
            failures.append(f"{name}: different bytes")
    return failures


def self_test() -> None:
    """Hand-written manifests: the checks that need no build."""
    files = {PACKAGE: "a" * 64, "build/wordpress/recipe-cards/recipe-cards.php": "b" * 64}
    linux = {"source": "1" * 40, "platform": "Linux x86_64", "node": "22.17.0", "files": files}
    assert differences(linux, dict(linux, platform="Darwin arm64")) == []
    other_source = dict(linux, platform="Darwin arm64", source="2" * 40, files={})
    assert differences(linux, other_source) == [
        f"the builds are of different sources (Git trees {'1' * 40} and {'2' * 40}); nothing was compared"
    ]
    changed = dict(linux, platform="Darwin arm64", files=dict(files, **{PACKAGE: "c" * 64}))
    assert differences(linux, changed) == [f"{PACKAGE}: different bytes"]
    extra = dict(linux, platform="Darwin arm64", files=dict(files, **{"build/extra.txt": "d" * 64}))
    assert differences(linux, extra) == ["build/extra.txt: only on Darwin arm64"]
    assert differences(linux, linux) == ["both records are from Linux x86_64; nothing was compared"]
    no_package = {name: digest for name, digest in files.items() if name != PACKAGE}
    assert differences(dict(linux, files=no_package), dict(linux, platform="Darwin arm64", files=no_package)) == [
        f"the build on Linux x86_64 wrote no {PACKAGE}"
    ]


def compare(first_directory: Path, second_directory: Path) -> None:
    first, second = load(first_directory), load(second_directory)
    failures = differences(first, second)
    if failures:
        raise SystemExit(
            f"Recipe Cards on {first['platform']} (Node {first['node']}) and {second['platform']} (Node {second['node']}):\n"
            + "\n".join(failures)
        )
    print(
        f"✓ the same bytes on {first['platform']} and {second['platform']}: {len(first['files'])} files of source tree "
        f"{first['source']}, ZIP sha256 {first['files'][PACKAGE]}"
    )


def main() -> None:
    arguments = sys.argv[1:]
    if arguments[:1] == ["record"] and len(arguments) in (2, 3):
        executable = Path(arguments[2]).resolve() if len(arguments) == 3 else REPOSITORY / "packages/cli/build/wphx.js"
        record(Path(arguments[1]).resolve(), executable)
    elif arguments[:1] == ["compare"] and len(arguments) == 3:
        self_test()
        compare(Path(arguments[1]), Path(arguments[2]))
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
