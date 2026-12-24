#!/usr/bin/env python3
"""Check the npm package `<slug>-client` that `wphx build` writes for a plugin's REST routes.

The plugin is packages/cli/test/rest-client, with one route of each kind. This
needs no WordPress: test-first-vertical.py calls the same client there. It
checks, with every expected value written by hand:

- the routes that index.d.ts declares (expected-routes.d.ts), the package's
  other files, and that none of them is in the plugin's ZIP;
- that consumer.ts, a site's own code, compiles with `tsc --strict`, and that
  each mistake in it does not; that index.js keeps its own JSDoc types;
- what the client sends and what it makes of each answer (runtime.mjs);
- that a second project gives the same bytes, and that renaming a field of an
  answer there breaks the unchanged consumer.

usage: test-rest-client.py <packages/cli/build/wphx.js>
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import zipfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/scaffold"))
plugin_production = import_module("test-plugin-production")

FIXTURE = ROOT / "packages/cli/test/rest-client"
TSC = ROOT / "packages/gutenberg/build-tooling/node_modules/typescript/bin/tsc"
SLUG = "workshop-desk"
PACKAGE = {
    "name": "workshop-desk-client",
    "version": "1.2.0",
    "description": "Typed client for the REST routes of the WordPress plugin workshop-desk.",
    "license": "GPL-2.0-or-later",
    "private": True,
    "type": "module",
    "sideEffects": False,
    "types": "./index.d.ts",
    "exports": {".": {"types": "./index.d.ts", "default": "./index.js"}},
}


def build(cli: Path, scratch: Path) -> Path:
    """Build the fixture as a new project below `scratch`; return the project."""
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    scratch.mkdir(parents=True, exist_ok=True)
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(scratch)])
    project = scratch / SLUG
    shutil.copytree(FIXTURE / "src", project / "src", dirs_exist_ok=True)
    runtime.command(project, "build")
    return project


def client_files(project: Path) -> dict[str, bytes]:
    client = project / "dist" / f"{SLUG}-client"
    return {path.relative_to(client).as_posix(): path.read_bytes() for path in client.rglob("*") if path.is_file()}


def compile_consumer(project: Path, scratch: Path) -> str:
    """What `tsc --strict` prints for consumer.ts, with the project's client installed beside it; empty when it compiles."""
    site = scratch / "site"
    shutil.rmtree(site, ignore_errors=True)
    shutil.copytree(project / "dist" / f"{SLUG}-client", site / "node_modules" / f"{SLUG}-client")
    (site / "package.json").write_text('{"type": "module"}\n')
    shutil.copyfile(FIXTURE / "consumer.ts", site / "consumer.ts")
    # A project for a browser or for Next.js has the DOM types; one for Node has those of @types/node.
    nodes = TSC.parents[2]
    shutil.copytree(nodes / "@types/node", site / "node_modules/@types/node")
    shutil.copytree(nodes / "undici-types", site / "node_modules/undici-types")
    return tsc(site, "consumer.ts") + tsc(site, "consumer.ts", lib=["es2022"], types=["node"])


def tsc(folder: Path, file: str, lib: list[str] = ["es2022", "dom", "dom.iterable"], types: list[str] = []) -> str:
    """The errors that `tsc --strict` finds in one file, TypeScript or JavaScript, of a folder."""
    options = {
        "strict": True,
        "exactOptionalPropertyTypes": True,
        "noUncheckedIndexedAccess": True,
        "module": "nodenext",
        "target": "es2022",
        "lib": lib,
        "types": types,
        "noEmit": True,
        "checkJs": True,
    }
    (folder / "tsconfig.json").write_text(json.dumps({"compilerOptions": options, "files": [file]}))
    result = subprocess.run(["node", str(TSC), "--pretty", "false"], cwd=folder, text=True, capture_output=True, check=False)
    assert (result.returncode == 0) == (result.stdout == "") and result.stderr == "", result
    return result.stdout


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-rest-client.py <packages/cli/build/wphx.js>")
    cli = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(prefix="wordpresshx-rest-client-") as raw:
        scratch = Path(raw).resolve()
        project = build(cli, scratch / "first")
        files = client_files(project)
        assert sorted(files) == ["index.d.ts", "index.js", "package.json"], sorted(files)
        assert json.loads(files["package.json"]) == PACKAGE, files["package.json"].decode()
        expected = (FIXTURE / "expected-routes.d.ts").read_text()
        declared = files["index.d.ts"].decode()
        assert declared.startswith(expected), declared[: len(expected)]
        with zipfile.ZipFile(project / "dist" / f"{SLUG}.zip") as archive:
            assert not [name for name in archive.namelist() if "client" in name], archive.namelist()

        assert (output := compile_consumer(project, scratch)) == "", output
        # The JavaScript follows the types in its own comments, the table of routes included.
        script = scratch / "script"
        shutil.copytree(project / "dist" / f"{SLUG}-client", script)
        (script / "index.d.ts").unlink()
        assert (output := tsc(script, "index.js")) == "", output
        subprocess.run(["node", str(FIXTURE / "runtime.mjs"), str(project / "dist" / f"{SLUG}-client")], check=True)

        second = build(cli, scratch / "second")
        assert client_files(second) == files, "two builds wrote different clients"
        handlers = second / "src/workshop/desk/Desk.hx"
        source = handlers.read_text()
        for before, after in (("final free:Int;", "final open:Int;"), ("free: query.page", "open: query.page")):
            assert source.count(before) == 1, before
            source = source.replace(before, after)
        handlers.write_text(source)
        plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name).command(second, "build")
        output = compile_consumer(second, scratch)
        line = (FIXTURE / "consumer.ts").read_text().split("session.free")[0].count("\n") + 1
        assert output.count(f"consumer.ts({line},") == output.count("Property 'free' does not exist") == output.count("error TS") == 2, output
    print(json.dumps({"check": "wordpresshx-rest-client-v1", "files": sorted(files), "outcome": "passed"}, sort_keys=True))


if __name__ == "__main__":
    main()
