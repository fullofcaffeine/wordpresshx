#!/usr/bin/env python3
"""Build a plugin whose blocks hold blocks, and use them in WordPress 7.0.

The project packages/cli/test/plugin-inner-blocks declares six blocks in
`nested.cards.Site`, all static but the shelf: a card list that admits only the blocks whose `parent`
names it (`allowedBlocks: []`), so cards, and has a template of two cards and
an earlier saved form; a card whose `parent` is the
list or the pair and which holds blocks of its own; a badge whose `ancestor`
is the list; a card pair whose template of two cards is locked
(`templateLock: All`); a shelf that admits WordPress's paragraph, a dynamic
block whose render function prints its paragraphs (`BlockContent`); and a
note with no relation. Their edit and save views use `InnerBlocksProps.edit`
and `InnerBlocksProps.save`; the shelf has no save view, as every dynamic
block saves its inner blocks. One `wphx build` must compile them, and the test
checks, with expected values written by hand:

- the plugin's files, the ZIP, each block's `block.json` against the goldens
  in packages/cli/test/plugin-inner-blocks/expected (their `parent`,
  `ancestor` and `allowedBlocks` as block names), and the editor script's
  dependencies;
- that a shelf whose render function takes no `BlockContent` fails the build
  at the shelf's `InnerBlocksProps.edit` (WPX6140, as WPHX2002 with its
  position), since the page would never show its paragraphs, and changes no
  output;
- in a fresh WordPress 7.0 site, that WordPress registers each block with
  those relations and gives the block editor the same ones
  (get_block_editor_server_block_settings), and that the blocks WordPress
  itself registers are exactly the `CoreBlock` values of the profile
  (packages/gutenberg/src/wordpress/hx/gutenberg/profile/wp70-release.core-blocks.json);
- in the editor, with SCRIPT_DEBUG on and no console error or warning,
  everything plugin-inner-blocks-playwright.mjs describes: insertion through
  the inserter where the relations admit a block and nowhere else, templates,
  the lock, undo and redo, the shelf's paragraphs saved inside its comment,
  reloaded valid and rendered on the public page, the stored posts, a reload,
  the public pages, a
  duplicate, copy and paste, a post stored with a block outside
  `allowedBlocks`, and a post
  stored in the card list's earlier form;
- no request of the editor run called _doing_it_wrong().

usage: test-plugin-inner-blocks.py <compiled-runtime-root>
"""

from __future__ import annotations

import json
import os
import re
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
Runtime = plugin_production.Runtime

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-inner-blocks"
CORE_BLOCKS = ROOT / "packages/gutenberg/src/wordpress/hx/gutenberg/profile/wp70-release.core-blocks.json"
COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
PLAYWRIGHT_IMAGE = "mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
SERVICE = "wordpress-mariadb"
SLUG = "nested-cards"
DIRECTORIES = ("card-list", "card", "badge", "card-pair", "shelf", "note")
SHELF_VIEW_PATH = "includes/markup/modules/6_nested/5_cards/6_markup/9_ShelfView/9_ShelfView.php"

# What WordPress holds for each block, from its block.json: null where block.json leaves the field out.
EXPECTED_RELATIONS = {
    "nested-cards/badge": {"parent": None, "ancestor": ["nested-cards/card-list"], "allowedBlocks": None},
    "nested-cards/card": {"parent": ["nested-cards/card-list", "nested-cards/card-pair"], "ancestor": None, "allowedBlocks": None},
    # An empty list stays one: WordPress reads block.json's allowedBlocks with isset() and gives the editor [].
    "nested-cards/card-list": {"parent": None, "ancestor": None, "allowedBlocks": []},
    "nested-cards/card-pair": {"parent": None, "ancestor": None, "allowedBlocks": ["nested-cards/card"]},
    "nested-cards/note": {"parent": None, "ancestor": None, "allowedBlocks": None},
    "nested-cards/shelf": {"parent": None, "ancestor": None, "allowedBlocks": ["core/paragraph"]},
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def install(project: Path) -> None:
    """The fixture's declaration, the shelf's attributes, views and markup, in the package that the plugin slug gives."""
    package = project / "src/nested/cards"
    for name in ("Site.hx", "Shelf.hx", "CardContext.hx"):
        shutil.copyfile(FIXTURE / name, package / name)
    for directory in ("editor", "markup"):
        target = package / directory
        target.mkdir(exist_ok=True)
        for source in sorted((FIXTURE / directory).glob("*.hx")):
            shutil.copyfile(source, target / source.name)


# The shelf's render function without its inner content: the page would never show the paragraphs that its edit view
# shows, so the editor compile refuses the edit view (wphx build tells it which render functions take no BlockContent).
RENDER_WITHOUT_CONTENT = (
    (", content:BlockContent):ServerMarkup", "):ServerMarkup"),
    ('<div class="shelf__items">{content}</div>', '<div class="shelf__items"></div>'),
)
REVERSE_ERROR = (
    "WPX6140: `nested-cards/shelf` shows inner blocks in its edit view, but its render function "
    "`nested.cards.markup.ShelfView.render` takes no `BlockContent`, so the page never shows them. Fix: Take a "
    "`BlockContent` in `ShelfView.render` after its attributes (and its context, when the block declares one), and print "
    "it; or remove `InnerBlocksProps.edit`."
)


def expect_reverse_error(runtime: Runtime, project: Path) -> str:
    """A build of the shelf with a render function that takes no BlockContent fails at its InnerBlocksProps.edit."""
    view = project / "src/nested/cards/markup/ShelfView.hx"
    good = view.read_text()
    bad = good
    for old, new in RENDER_WITHOUT_CONTENT:
        require(bad.count(old) == 1, f"ShelfView.hx no longer holds {old}")
        bad = bad.replace(old, new)
    edit = (project / "src/nested/cards/editor/ShelfViews.hx").read_text()
    line = edit[: edit.index("InnerBlocksProps.edit(")].count("\n") + 1
    before = plugin_production.snapshot(project)
    view.write_text(bad)
    try:
        documents = runtime.command(project, "build", expected=5)
    finally:
        view.write_text(good)
    failure = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
    message = str(failure["message"])
    require(failure["code"] == "WPHX2002", f"the build failed with {failure}")
    require(REVERSE_ERROR in message, f"the build failed with another message: {message}")
    require(f"src/nested/cards/editor/ShelfViews.hx:{line}:" in message, f"the error is not at the shelf's InnerBlocksProps.edit: {message}")
    require(plugin_production.snapshot(project) == before, "the failed build changed the output")
    runtime.no_write += 1
    return message.splitlines()[0]


def build(runtime: Runtime, evidence: Path) -> dict[str, object]:
    parent = evidence / "nested"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    install(project)
    documents = runtime.command(project, "build")
    require(any(value.get("event") == "build-published" for value in documents), "the build published nothing")
    stages = {value["stage"]: value["status"] for value in documents if value.get("event") in ("stage-completed", "stage-skipped")}
    require(stages["browser-emission"] == "passed" and stages["asset-build"] == "passed", f"unexpected build stages: {stages}")

    plugin = project / "build/wordpress" / SLUG
    plugin_files = [
        f"{SLUG}.php",
        "includes/Bootstrap.php",
        "includes/PrivateBridge.php",
        "includes/autoload.php",
        "includes/register-adapters.php",
        SHELF_VIEW_PATH,
        *[f"blocks/{directory}/block.json" for directory in DIRECTORIES],
        "editor/editor.js",
        "editor/editor.asset.php",
        "third-party-licenses.txt",
    ]
    files = sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file())
    require(files == sorted(plugin_files), f"the plugin has other files: {files}")
    plugin_production.assert_public_plugin_permissions(plugin)
    blocks_lane.assert_package_holds(project, SLUG, plugin_files)
    for directory in DIRECTORIES:
        expected = json.loads((FIXTURE / "expected" / f"{directory}.block.json").read_text())
        metadata = (plugin / "blocks" / directory / "block.json").read_bytes()
        require(json.loads(metadata) == expected, f"blocks/{directory}/block.json differs from its golden: {metadata!r}")
        require(metadata == (json.dumps(expected, sort_keys=True, separators=(",", ":")) + "\n").encode(), f"blocks/{directory}/block.json is not canonical")
    expected_asset = json.loads((FIXTURE / "expected/editor-asset.json").read_text())
    dependencies, version = blocks_lane.parse_asset(plugin / "editor/editor.asset.php", f"wphx-{SLUG}-editor")
    require(dependencies == expected_asset["dependencies"], f"the editor script depends on {dependencies}")
    script = (plugin / "editor/editor.js").read_text()
    # WordPress's own hook, through the block editor's global; the blocks register in declaration order.
    require("window.wp.blockEditor" in script and "useInnerBlocksProps" in script, "the editor script does not use useInnerBlocksProps")
    registered = re.findall(r'registerBlockType\)\("(nested-cards/[a-z-]+)"', script)
    require(registered == [f"{SLUG}/{directory}" for directory in DIRECTORIES], f"the editor script registers {registered}")
    # Every dynamic block saves InnerBlocks.Content, through the block editor's global.
    require("InnerBlocks.Content" in script, "the editor script does not save the shelf's inner blocks")
    reverse = expect_reverse_error(runtime, project)
    return {"plugin": plugin, "version": version, "dependencies": dependencies, "reverseError": reverse}


class Site:
    """A fresh WordPress 7.0/MariaDB site from the repository's pinned images."""

    def __init__(self) -> None:
        self.project = f"wordpresshx-inner-blocks-{os.getpid()}"
        self.compose = ["docker", "compose", "--project-name", self.project, "--file", str(COMPOSE_FILE), "--profile", "mariadb"]

    def run(self, *arguments: str) -> str:
        result = subprocess.run([*self.compose, *arguments], text=True, stdout=subprocess.PIPE, stderr=sys.stderr, check=False)
        require(result.returncode == 0, f"docker compose {' '.join(arguments)} exited {result.returncode}:\n{result.stdout}")
        return result.stdout

    def php(self, *arguments: str) -> object:
        """Run a PHP helper in the WordPress container; its last line is JSON."""
        output = self.run("exec", "--no-TTY", SERVICE, "php", *arguments).rstrip("\n")
        return json.loads(output.rpartition("\n")[2])

    def start(self) -> None:
        subprocess.run([sys.executable, str(ROOT / "scripts/docker/check-image-lock.py")], check=True, stdout=sys.stderr)
        self.down()
        subprocess.run(["bash", str(ROOT / "scripts/ci/fetch.sh"), *self.compose, "pull", "mariadb", SERVICE], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/verify-distribution.py")], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/start-containers.py"), *self.compose, "up", "--detach", "--wait", "--wait-timeout", "180", "mariadb", SERVICE], check=True, stdout=sys.stderr)
        exec_prefix = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", SERVICE])
        subprocess.run(
            ["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 120 {exec_prefix}"],
            check=True,
            stdout=sys.stderr,
        )

    def copy(self, source: Path, destination: str) -> None:
        self.run("cp", str(source), f"{SERVICE}:{destination}")

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], capture_output=True, check=False)


def run_editor(site: Site, scratch: Path) -> dict[str, object]:
    tooling = scratch / "tooling"
    tooling.mkdir()
    script = "plugin-inner-blocks-playwright.mjs"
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


def wordpress(plugin: Path, scratch: Path) -> dict[str, object]:
    site = Site()
    try:
        site.start()
        install = site.php("/opt/wordpresshx/install.php")
        require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
        for helper in ("plugin-blocks-wordpress.php", "plugin-inner-blocks-wordpress.php"):
            site.copy(SCRIPT_DIRECTORY / helper, f"/opt/wordpresshx/{helper}")
        # One must-use plugin records every _doing_it_wrong() call of the browser's requests; the other turns off the
        # block directory, whose inserter panel would search WordPress.org.
        site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
        for mu_plugin in ("widgets-probe-mu-plugin.php", "no-block-directory-mu-plugin.php"):
            site.copy(SCRIPT_DIRECTORY / mu_plugin, f"/var/www/html/wp-content/mu-plugins/{mu_plugin}")
        site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
        activation = site.php("/opt/wordpresshx/plugin-blocks-wordpress.php", "activate", SLUG, f"{SLUG}/card-list")
        require(activation == {"activationOutputBytes": 0, "pluginActive": True}, f"the plugin did not activate cleanly: {activation!r}")

        probe = site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "probe", SLUG)
        require(isinstance(probe, dict), f"unexpected probe: {probe!r}")
        expected_blocks = {name: {"registered": relations, "editor": relations} for name, relations in EXPECTED_RELATIONS.items()}
        require(probe["blocks"] == expected_blocks, f"WordPress holds other relations:\n{json.dumps(probe['blocks'], indent=2)}")
        start = '<section class="shelf wp-block-nested-cards-shelf"><h2>Reading</h2>'
        end = '<div class="shelf__items"></div></section>'
        nested = start + '<p class="shelf__card">Art &amp; craft</p>' + end
        require(probe["shelves"] == nested + start + end, f"unexpected nested and standalone shelves: {probe['shelves']!r}")
        # The oracle for CoreBlock: the blocks that WordPress 7.0 itself registers. CoreBlock has the ones with a
        # block.json; WordPress also registers the legacy core/post-comments from PHP, without one and hidden from the
        # inserter (register_legacy_post_comments_block in wp-includes/blocks/comments.php).
        profile_names = [entry["name"] for entry in json.loads(CORE_BLOCKS.read_text())["blocks"]]
        expected_core = sorted([*profile_names, "core/post-comments"])
        require(probe["coreBlocks"] == expected_core, f"WordPress registers other core blocks than CoreBlock lists: "
                f"only WordPress {sorted(set(probe['coreBlocks']) - set(expected_core))}, only CoreBlock {sorted(set(expected_core) - set(probe['coreBlocks']))}")

        on = site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "script-debug", "on")
        require(on == {"scriptDebug": True}, f"unexpected SCRIPT_DEBUG change: {on!r}")
        try:
            editor = run_editor(site, scratch)
        finally:
            site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "script-debug", "off")
        doing_it_wrong = site.php("/opt/wordpresshx/plugin-blocks-wordpress.php", "doing-it-wrong", SLUG, f"{SLUG}/card-list")
        require(doing_it_wrong == [], f"WordPress reported _doing_it_wrong() during the editor run: {doing_it_wrong!r}")
    finally:
        site.down()
    return {"relations": len(expected_blocks), "coreBlocks": len(profile_names), "editor": editor}


def run(shared_runtime: Path) -> dict[str, object]:
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-inner-blocks-") as raw:
        evidence = Path(raw).resolve()
        runtime = Runtime(blocks_lane.private_runtime(shared_runtime, evidence), plugin_production.exact_environment())
        built = build(runtime, evidence)
        built_seconds = round(time.monotonic() - started)
        site = wordpress(built["plugin"], evidence)
    return {
        "check": "wordpresshx-plugin-inner-blocks-v1",
        "blocks": len(DIRECTORIES),
        "editorDependencies": built["dependencies"],
        "reverseError": built["reverseError"],
        "wordpress": site,
        "seconds": {"build": built_seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-inner-blocks.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
