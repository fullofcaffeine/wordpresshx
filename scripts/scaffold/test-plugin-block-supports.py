#!/usr/bin/env python3
"""Build a plugin whose blocks declare typed supports, and use them in WordPress 7.0.

The project packages/cli/test/plugin-block-supports declares eight static
blocks in `typed.supports.Site`: a row whose `supports.layout` is a flex row
that does not wrap, centred, without the orientation control; a gallery whose
`supports.layout` is a grid of columns at least 16rem wide, in an element
inside it; a box whose padding may be set at the top and bottom only and
whose margin only on the vertical axis; a badge with two block styles,
plain, the default, and framed; and a panel with three block variations, one
without a scope, one for the inserter and the toolbar's switcher, and one for
the switcher only, each with its tone and two with inner blocks; the panel
also becomes a frame that keeps its blocks; and a label and a label list,
where a label becomes a list of one label and several labels merge into one
list. One `wphx build` must compile them, and the test checks, with expected
values written by hand:

- the plugin's files, the ZIP, each block's `block.json` against the goldens
  in packages/cli/test/plugin-block-supports/expected (the typed supports as
  the pinned block.json schema writes them), and the editor script's
  dependencies;
- in a fresh WordPress 7.0 site with its default theme, Twenty Twenty-Five,
  that WordPress registers each block with those supports, styles and
  variations and gives the block editor the same ones;
- in the editor, with SCRIPT_DEBUG on and no console error or warning,
  everything plugin-block-supports-playwright.mjs describes: each support's
  control in the block inspector, and each support's classes and styles on
  the block's elements in the editor, in the stored post and on the public
  page; the block styles in the Styles panel, and the class of the chosen
  one; the block variations in the inserter and the toolbar's switcher, the
  attributes and blocks that inserting one gives, and the saved post; and the
  block transforms in the switcher's "Transform to", the attributes and inner
  blocks that they give, the labels that several merge into, and undo;
- no request of the editor run called _doing_it_wrong().

usage: test-plugin-block-supports.py <compiled-runtime-root>
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from importlib import import_module  # noqa: E402

plugin_production = import_module("test-plugin-production")
blocks_lane = import_module("test-plugin-blocks")
inner_blocks = import_module("test-plugin-inner-blocks")
Runtime = plugin_production.Runtime
Site = inner_blocks.Site
require = inner_blocks.require

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-block-supports"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
PLAYWRIGHT_IMAGE = inner_blocks.PLAYWRIGHT_IMAGE
SERVICE = inner_blocks.SERVICE
SLUG = "typed-supports"
DIRECTORIES = ("row", "gallery", "box", "badge", "panel", "label", "label-list", "frame")


def install(project: Path) -> None:
    """The fixture's declaration and views, in the package that the plugin slug gives."""
    package = project / "src/typed/supports"
    shutil.copyfile(FIXTURE / "Site.hx", package / "Site.hx")
    editor = package / "editor"
    editor.mkdir(exist_ok=True)
    for source in sorted((FIXTURE / "editor").glob("*.hx")):
        shutil.copyfile(source, editor / source.name)


def build(runtime: Runtime, evidence: Path) -> dict[str, object]:
    parent = evidence / "supports"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    install(project)
    documents = runtime.command(project, "build")
    require(any(value.get("event") == "build-published" for value in documents), "the build published nothing")

    plugin = project / "build/wordpress" / SLUG
    plugin_files = [
        f"{SLUG}.php",
        "includes/Bootstrap.php",
        "includes/PrivateBridge.php",
        "includes/autoload.php",
        "includes/register-adapters.php",
        *[f"blocks/{directory}/block.json" for directory in DIRECTORIES],
        "editor/editor.js",
        "editor/editor.asset.php",
        "third-party-licenses.txt",
    ]
    files = sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file())
    require(files == sorted(plugin_files), f"the plugin has other files: {files}")
    plugin_production.assert_public_plugin_permissions(plugin)
    blocks_lane.assert_package_holds(project, SLUG, plugin_files)
    supports = {}
    for directory in DIRECTORIES:
        expected = json.loads((FIXTURE / "expected" / f"{directory}.block.json").read_text())
        metadata = (plugin / "blocks" / directory / "block.json").read_bytes()
        require(json.loads(metadata) == expected, f"blocks/{directory}/block.json differs from its golden: {metadata!r}")
        require(metadata == (json.dumps(expected, sort_keys=True, separators=(",", ":")) + "\n").encode(), f"blocks/{directory}/block.json is not canonical")
        # What WordPress holds for the block: its supports, or null without any, and its styles, or none.
        supports[f"{SLUG}/{directory}"] = {
            "supports": expected.get("supports"),
            "styles": expected.get("styles", []),
            "variations": expected.get("variations", []),
        }
    expected_asset = json.loads((FIXTURE / "expected/editor-asset.json").read_text())
    dependencies, version = blocks_lane.parse_asset(plugin / "editor/editor.asset.php", f"wphx-{SLUG}-editor")
    require(dependencies == expected_asset["dependencies"], f"the editor script depends on {dependencies}")
    return {"plugin": plugin, "version": version, "dependencies": dependencies, "supports": supports}


def run_editor(site: Site, scratch: Path) -> dict[str, object]:
    tooling = scratch / "tooling"
    tooling.mkdir()
    script = "plugin-block-supports-playwright.mjs"
    shutil.copyfile(SCRIPT_DIRECTORY / script, tooling / script)
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", f"{site.project}_default", "--ipc=host",
            # node_modules sits beside the script's directory, so Docker makes no mount point in it.
            "--mount", f"type=bind,src={tooling},dst=/work/tooling",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", script, f"http://{SERVICE}", "/work/tooling/evidence.json",
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"the Playwright check exited {result.returncode} (137 means the container was killed)")
    evidence = json.loads((tooling / "evidence.json").read_text())
    require(evidence.get("outcome") == "passed", f"the editor check failed: {evidence!r}")
    return evidence


def wordpress(plugin: Path, supports: dict[str, object], scratch: Path) -> dict[str, object]:
    site = Site()
    try:
        site.start()
        install_result = site.php("/opt/wordpresshx/install.php")
        require(install_result == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install_result!r}")
        for helper in ("plugin-blocks-wordpress.php", "plugin-inner-blocks-wordpress.php", "plugin-block-supports-wordpress.php"):
            site.copy(SCRIPT_DIRECTORY / helper, f"/opt/wordpresshx/{helper}")
        # One must-use plugin records every _doing_it_wrong() call of the browser's requests; the other turns off the
        # block directory, whose inserter panel would search WordPress.org.
        site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
        for mu_plugin in ("widgets-probe-mu-plugin.php", "no-block-directory-mu-plugin.php"):
            site.copy(SCRIPT_DIRECTORY / mu_plugin, f"/var/www/html/wp-content/mu-plugins/{mu_plugin}")
        site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
        activation = site.php("/opt/wordpresshx/plugin-blocks-wordpress.php", "activate", SLUG, f"{SLUG}/row")
        require(activation == {"activationOutputBytes": 0, "pluginActive": True}, f"the plugin did not activate cleanly: {activation!r}")

        probe = site.php("/opt/wordpresshx/plugin-block-supports-wordpress.php", SLUG)
        require(isinstance(probe, dict), f"unexpected probe: {probe!r}")
        # The editor's controls and the layout styles depend on the theme: Twenty Twenty-Five, WordPress 7.0's default,
        # has a theme.json that turns on the spacing controls and the block gap.
        require(probe["theme"] == {"stylesheet": "twentytwentyfive", "hasThemeJson": True}, f"unexpected theme: {probe['theme']!r}")
        expected_blocks = {name: {"registered": value, "editor": value} for name, value in supports.items()}
        require(probe["blocks"] == expected_blocks, f"WordPress holds other supports:\n{json.dumps(probe['blocks'], indent=2)}")

        on = site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "script-debug", "on")
        require(on == {"scriptDebug": True}, f"unexpected SCRIPT_DEBUG change: {on!r}")
        try:
            editor = run_editor(site, scratch)
        finally:
            site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "script-debug", "off")
        doing_it_wrong = site.php("/opt/wordpresshx/plugin-blocks-wordpress.php", "doing-it-wrong", SLUG, f"{SLUG}/row")
        require(doing_it_wrong == [], f"WordPress reported _doing_it_wrong() during the editor run: {doing_it_wrong!r}")
    finally:
        site.down()
    return {"blocks": len(expected_blocks), "editor": editor}


def run(shared_runtime: Path) -> dict[str, object]:
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-block-supports-") as raw:
        evidence = Path(raw).resolve()
        runtime = Runtime(blocks_lane.private_runtime(shared_runtime, evidence), plugin_production.exact_environment())
        built = build(runtime, evidence)
        built_seconds = round(time.monotonic() - started)
        site = wordpress(built["plugin"], built["supports"], evidence)
    return {
        "check": "wordpresshx-plugin-block-supports-v1",
        "blocks": len(DIRECTORIES),
        "editorDependencies": built["dependencies"],
        "wordpress": site,
        "seconds": {"build": built_seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-block-supports.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
