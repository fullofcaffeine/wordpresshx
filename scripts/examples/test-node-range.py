#!/usr/bin/env python3
"""Check that the Node runtime does not change a wphx build, and that a Node outside the supported range only warns.

    python3 scripts/examples/test-node-range.py <node version> <reference node bin> <outside node bin> [<wphx.js>]

The default wphx.js is packages/cli/build/wphx.js. The CI job `node (...)`
runs it after scripts/examples/test-quick-start.sh with its matrix version as
<node version>, which must be the Node first on PATH; the bin directory of
Node 22.17.0 (the floor of the supported range) as the reference; and the bin
directory of Node 22.14.0 as the version outside the range.

1. Recipe Cards (the files Git tracks in examples/first-vertical) is built
   twice in fresh copies: once with the Node first on PATH, once with the
   reference Node and its npm first on PATH. Every file under build/ and
   dist/, the plugin ZIP among them, must have the same bytes. Both builds
   use the same installed tooling, so this compares Node runtimes, not npm
   installs.
2. With the outside Node first on PATH, `wphx doctor` must pass with a
   warning for runtime.node whose fix names <node version> among the versions
   CI checks, and `wphx check` must pass with one WPHX1018 warning
   diagnostic. The expected lines are written here by hand.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[2]
EXAMPLE = "examples/first-vertical"
RANGE = "^22.17.0 || ^24.11.0 || ^26.1.0"


def node_version(bin_directory: Path | None) -> str:
    node = str(bin_directory / "node") if bin_directory else "node"
    return subprocess.run([node, "--version"], text=True, capture_output=True, check=True).stdout.strip().removeprefix("v")


def copy_example(target: Path) -> None:
    tracked = subprocess.run(
        ["git", "-C", str(REPOSITORY), "ls-files", "-z", "--", EXAMPLE], capture_output=True, check=True
    ).stdout.decode().split("\0")
    for relative in filter(None, tracked):
        destination = target / Path(relative).relative_to(EXAMPLE)
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(REPOSITORY / relative, destination)


def environment(bin_directory: Path | None) -> dict[str, str]:
    env = dict(os.environ)
    if bin_directory is not None:
        env["PATH"] = f"{bin_directory}{os.pathsep}{env['PATH']}"
    return env


def wphx(executable: Path, project: Path, bin_directory: Path | None, *arguments: str) -> subprocess.CompletedProcess[str]:
    node = str(bin_directory / "node") if bin_directory else "node"
    return subprocess.run(
        [node, str(executable), *arguments],
        cwd=project,
        env=environment(bin_directory),
        text=True,
        capture_output=True,
        check=False,
        timeout=900,
    )


def hashes(project: Path) -> dict[str, str]:
    result = {}
    for root in ("build", "dist"):
        for path in sorted((project / root).rglob("*")):
            if path.is_file():
                result[path.relative_to(project).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


def load_contract():
    spec = importlib.util.spec_from_file_location("project_cli_contract", REPOSITORY / "scripts/project-cli/test-contract.py")
    if spec is None or spec.loader is None:
        raise SystemExit("cannot load scripts/project-cli/test-contract.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> None:
    if len(sys.argv) not in (4, 5):
        raise SystemExit(__doc__)
    expected_version = sys.argv[1]
    reference = Path(sys.argv[2]).resolve()
    outside = Path(sys.argv[3]).resolve()
    executable = Path(sys.argv[4]).resolve() if len(sys.argv) == 5 else REPOSITORY / "packages/cli/build/wphx.js"
    current_version, reference_version, outside_version = node_version(None), node_version(reference), node_version(outside)
    if current_version != expected_version:
        raise SystemExit(f"the Node first on PATH is {current_version}, expected {expected_version}")
    if reference_version != "22.17.0":
        raise SystemExit(f"the reference Node must be 22.17.0, found {reference_version} in {reference}")
    if current_version == reference_version:
        raise SystemExit("the Node first on PATH is the reference Node; there is nothing to compare")
    failures: list[str] = []
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-node-range-", dir=temporary_parent) as directory:
        root = Path(directory)
        builds = {}
        for label, bin_directory, version in (("current", None, current_version), ("reference", reference, reference_version)):
            project = root / label
            copy_example(project)
            result = wphx(executable, project, bin_directory, "build")
            if result.returncode != 0:
                raise SystemExit(f"wphx build on Node {version} exited {result.returncode}:\n{result.stdout}{result.stderr}")
            builds[version] = hashes(project)
            print(f"✓ Recipe Cards built on Node {version}: {len(builds[version])} files")
        first, second = builds[current_version], builds[reference_version]
        if "dist/recipe-cards.zip" not in first:
            failures.append("the build wrote no dist/recipe-cards.zip")
        differing = sorted(name for name in set(first) | set(second) if first.get(name) != second.get(name))
        if differing:
            failures.append(f"builds on Node {current_version} and {reference_version} differ in: {differing}")
        else:
            # The commit names the source: in a pull request, CI builds the merge with main, not the branch head.
            commit = subprocess.run(["git", "-C", str(REPOSITORY), "rev-parse", "HEAD"], text=True, capture_output=True, check=True).stdout.strip()
            print(
                f"✓ the same bytes on Node {current_version} and {reference_version}, "
                f"ZIP sha256 {first.get('dist/recipe-cards.zip', '')} of commit {commit}"
            )

        project = root / "current"
        doctor = wphx(executable, project, outside, "doctor")
        expected = [
            f"  ! runtime.node: {outside_version} (outside the supported range {RANGE})",
            f"    fix: Use a Node in the supported range, {RANGE}, which ships a supported npm; CI checks Node 22.17.0, 24.24.0 "
            f"and 26.1.0, for example `nvm install 26.1.0`. wphx may work on Node {outside_version}, but no check runs on it.",
        ]
        lines = doctor.stdout.splitlines()
        # The fix names the versions CI checks; the version this job runs must be one of them.
        names_this_node = any(line.startswith("    fix:") and f" {expected_version}" in line for line in lines)
        if doctor.returncode != 0 or "Doctor: passed" not in lines or any(line not in lines for line in expected) or not names_this_node:
            failures.append(f"wphx doctor on Node {outside_version} exited {doctor.returncode} with:\n{doctor.stdout}{doctor.stderr}")
        else:
            print(f"✓ wphx doctor on Node {outside_version}: passed, with a warning")

        message = f"Node {outside_version} is outside the supported range ({RANGE}); the command continues."
        check = wphx(executable, project, outside, "check", "--json")
        contract = load_contract()
        validator = contract.ClosedSchemaValidator(json.loads((REPOSITORY / "schemas/cli-event.schema.json").read_text()))
        events = [json.loads(line) for line in check.stdout.splitlines()]
        # Only the diagnostic is validated here: other check events carry fields
        # the schema does not list yet (wordpresshx-sdk-plan.6.21).
        for event in events:
            if event["event"] == "diagnostic":
                try:
                    validator.validate(event)
                except contract.ContractError as error:
                    failures.append(f"wphx check --json printed an invalid diagnostic event: {error}")
        diagnostics = [event["payload"]["diagnostic"] for event in events if event["event"] == "diagnostic"]
        expected_diagnostic = {"code": "WPHX1018", "severity": "warning", "message": message}
        if (
            check.returncode != 0
            or len(diagnostics) != 1
            or {key: diagnostics[0].get(key) for key in expected_diagnostic} != expected_diagnostic
            or not events
            or events[-1]["payload"].get("exitCode") != 0
        ):
            failures.append(f"wphx check --json on Node {outside_version} exited {check.returncode} with diagnostics {diagnostics}")
        human = wphx(executable, project, outside, "check")
        if human.returncode != 0 or f"wphx warning WPHX1018 [configuration]: {message}" not in human.stderr.splitlines():
            failures.append(f"wphx check on Node {outside_version} exited {human.returncode} with:\n{human.stderr}")
        if not failures:
            print(f"✓ wphx check on Node {outside_version}: passed, with one WPHX1018 warning")
    if failures:
        raise SystemExit("Node range checks failed:\n" + "\n".join(failures))
    print("Node range checks passed")


if __name__ == "__main__":
    main()
