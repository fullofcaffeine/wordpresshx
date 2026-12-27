#!/usr/bin/env python3
"""npm packages in a plugin project that `wphx new plugin` writes.

A new plugin is checked and built, a small package is installed in it with
`npm install`, and it is checked and built again: the plugin's folder and its
ZIP must have the same bytes, since no source of the plugin uses the package.
The package comes from a local archive and npm runs with `--offline` and an
empty cache, so the install fails if the project names any package that npm
would have to look up in a registry.

Then the same with a project from before wordpresshx-khj.1.193, whose
package.json names `@wordpress-hx/cli` 0.0.0, a version that is in no
registry, and whose project lock holds the SHA-256 of both npm files. wphx
refuses that lock until `wphx lock` writes it again, and then builds the
project as it is, and also after its author deletes that line and installs the
package. A project may still name an exact version of the CLI
package, but not a range.

  python3 scripts/scaffold/test-npm-install.py <compiled-runtime-root>
"""

from __future__ import annotations

import concurrent.futures
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_production = import_module("test-plugin-production")

SLUG = "shop-notes"
CLI_PACKAGE = "@wordpress-hx/cli"
ENGINES = {"node": "^22.17.0 || ^24.11.0 || ^26.1.0"}
Runtime = plugin_production.Runtime
Snapshot = dict[str, tuple[str, int, "bytes | str"]]


def npm(arguments: list[str], cwd: Path, environment: dict[str, str]) -> None:
    result = subprocess.run(["npm", *arguments], cwd=cwd, env=environment, text=True, capture_output=True, check=False)
    assert result.returncode == 0, f"npm {' '.join(arguments)} exited {result.returncode}\n{result.stdout}\n{result.stderr}"


def small_package(evidence: Path, environment: dict[str, str]) -> Path:
    source = evidence / "tiny-greeting"
    source.mkdir()
    (source / "package.json").write_text('{"name": "tiny-greeting", "version": "1.0.0", "main": "index.js"}\n')
    (source / "index.js").write_text('module.exports = (name) => "Hello, " + name;\n')
    npm(["pack", "--pack-destination", str(evidence)], source, environment)
    return evidence / "tiny-greeting-1.0.0.tgz"


def install(project: Path, package: Path, environment: dict[str, str]) -> None:
    npm(["install", str(package), "--offline", "--no-audit", "--no-fund"], project, environment)
    assert (project / "node_modules/tiny-greeting/index.js").is_file()
    assert "tiny-greeting" in json.loads((project / "package.json").read_text())["dependencies"]
    assert "node_modules/tiny-greeting" in json.loads((project / "package-lock.json").read_text())["packages"]


def plugin_output(project: Path) -> Snapshot:
    """The plugin's folder and its ZIP: what a site gets.

    The build's own manifest and reports beside them name the digest of every
    input file, package.json among them, so those files may change.
    """
    output = {
        path: value
        for path, value in plugin_production.output_snapshot(project).items()
        if path.startswith(f"build/wordpress/{SLUG}/") or path.endswith(".zip")
    }
    assert f"build/wordpress/{SLUG}/{SLUG}.php" in output, sorted(output)
    assert any(path.endswith(".zip") for path in output), sorted(output)
    return output


def check_and_build(runtime: Runtime, project: Path) -> Snapshot:
    runtime.command(project, "check")
    runtime.command(project, "build")
    return plugin_output(project)


def make_older(project: Path) -> None:
    """Give a new project the npm files and the lock that wphx wrote before wordpresshx-khj.1.193."""
    manifest_path = project / "package.json"
    manifest = json.loads(manifest_path.read_text())
    older: dict[str, object] = {}
    for name, value in manifest.items():
        if name == "engines":
            older["devDependencies"] = {CLI_PACKAGE: "0.0.0"}
        older[name] = value
    manifest_path.write_text(json.dumps(older, indent=2) + "\n")
    root = {"name": SLUG, "version": "0.0.0", "devDependencies": {CLI_PACKAGE: "0.0.0"}, "engines": ENGINES}
    cli = {"version": "0.0.0", "dev": True, "bin": {"wphx": "build/index.js"}, "engines": ENGINES}
    npm_lock = {
        "name": SLUG,
        "version": "0.0.0",
        "lockfileVersion": 3,
        "requires": True,
        "packages": {"": root, f"node_modules/{CLI_PACKAGE}": cli},
    }
    (project / "package-lock.json").write_text(json.dumps(npm_lock, indent=2) + "\n")

    lock_path = project / ".wphx/project.lock.json"
    lock = json.loads(lock_path.read_text())
    for record in (lock["packageGraph"]["manifest"], lock["packageGraph"]["lockfile"]):
        record["sha256"] = hashlib.sha256((project / record["path"]).read_bytes()).hexdigest()
    del lock["lockDigest"]
    lock["lockDigest"] = hashlib.sha256(plugin_production.canonical(lock).rstrip(b"\n")).hexdigest()
    lock_path.write_bytes(plugin_production.canonical(lock))


def write_cli_version(project: Path, version: str | None) -> None:
    path = project / "package.json"
    manifest = json.loads(path.read_text())
    if version is None:
        del manifest["devDependencies"]
    else:
        manifest["devDependencies"] = {CLI_PACKAGE: version}
    path.write_text(json.dumps(manifest, indent=2) + "\n")


def run(runtime_root: Path) -> dict[str, object]:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-npm-install-") as raw:
        evidence = Path(raw).resolve()
        environment = plugin_production.exact_environment()
        environment["npm_config_cache"] = str(evidence / "npm-cache")
        environment["npm_config_update_notifier"] = "false"
        runtime = Runtime(runtime_root, environment)
        package = small_package(evidence, environment)

        new_parent = evidence / "new"
        new_parent.mkdir()
        runtime.scaffold(["new", "plugin", SLUG, "--project", str(new_parent)])
        project = new_parent / SLUG
        older = evidence / "older" / SLUG
        shutil.copytree(project, older)

        def new_project() -> tuple[Snapshot, Snapshot]:
            assert CLI_PACKAGE not in (project / "package.json").read_text()
            assert CLI_PACKAGE not in (project / "package-lock.json").read_text()
            before = check_and_build(runtime, project)
            install(project, package, environment)
            return before, check_and_build(runtime, project)

        def older_project() -> tuple[Snapshot, Snapshot]:
            make_older(older)
            plugin_production.expect_command_no_write(runtime, older, "check", 3, "WPHX1019")
            runtime.invoke(["lock", "--project", str(older)])
            before = check_and_build(runtime, older)
            write_cli_version(older, None)
            install(older, package, environment)
            assert CLI_PACKAGE not in (older / "package-lock.json").read_text()
            return before, check_and_build(runtime, older)

        # Two separate projects, so they build at the same time.
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            new, old = [future.result() for future in (pool.submit(new_project), pool.submit(older_project))]
        assert new[0] == new[1], "npm install changed the new plugin"
        assert old[0] == old[1], "npm install changed the older project's plugin"
        assert new[0] == old[0], "the older project builds another plugin"

        write_cli_version(project, "1.2.3")
        runtime.command(project, "check")
        write_cli_version(project, "^1.2.3")
        plugin_production.expect_command_no_write(runtime, project, "check", 3, "WPHX1013")
        return {
            "schema": "wordpress-hx.npm-install-summary.v1",
            "positiveCases": runtime.positive,
            "negativeCases": runtime.negative,
            "pluginFiles": len(new[0]),
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-npm-install.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
