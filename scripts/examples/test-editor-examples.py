#!/usr/bin/env python3
"""Build the two editor examples with `wphx build` and use them in WordPress 7.0.

examples/editor-sidebar (slug todo-readiness) declares one sidebar with
`Editor.sidebar`; examples/todo-data-store-lab (slug todo-lab) declares a
store, an onLoad function and a sidebar. Neither has a block. With the wphx
entry given as the first argument (packages/cli/build/wphx.js), this script:

1. copies each example's committed source to a temporary directory twice and
   runs `wphx build` in each copy: the build publishes, the browser and asset
   stages run, the plugin folder holds exactly the files listed below, the
   editor script depends on exactly the handles listed below, the ZIP holds
   the folder byte for byte, and the two builds' ZIPs are byte-identical;
   every PHP file of the plugin passes `php -l` on the pinned PHP 7.4 and
   8.4 images (docker/images.lock.json);
   the editor-sidebar example's generated adapter must be the hand-reviewed
   scripts/examples/expected/todo-readiness-PrivateBridge.php, and
   `wphx test --targets interp,php,node` must pass in the data-store example;
   `wp i18n make-pot` (WP-CLI 2.12.0, wp_i18n.py) on the sidebar example's
   plugin must find exactly SIDEBAR_MESSAGES, its title and Runway's tr
   texts, in editor/extensions.js; the hand-written
   scripts/examples/todo-readiness-de_DE.po then gets the plugin's
   references (`update-po`) and becomes that script's JSON file
   (`make-json`), named after the md5 of editor/extensions.js;
2. starts a fresh WordPress 7.0/MySQL site from the repository's pinned
   images and installs each ZIP the way Plugins > Add New Plugin > Upload
   Plugin does (Plugin_Upgrader, as the web server user), then activates it;
3. checks in WordPress that the generated adapter, hooked to
   enqueue_block_editor_assets, enqueues the editor extensions script once,
   under wphx-<slug>-editor-extensions, at the plugin's editor/extensions.js,
   in the footer, with the plugin's translations (its text domain is the
   slug), and does nothing in a widgets editor, where wp-edit-widgets is
   enqueued first;
4. in Playwright (the pinned image of the blocks lane), uses each sidebar in
   the block editor (editor-sidebar-playwright.mjs and
   todo-data-store-lab-playwright.mjs list every step): the Options menu
   entry with the keyboard, the controls, the store's actions and
   subscription, the failed and retried sync, axe, focus after closing,
   post-only visibility, one load of the editor script, no console or page
   errors, and, for the sidebar example, the title and the panel in German
   for an administrator whose language is German, with the < > and & of a
   translation shown as text (the JSON file is installed where WordPress.org
   language packs go);
5. deactivates and deletes each plugin as the Plugins screen does.

In the same site it then uses the block of packages/cli/test/rest-calls, which
calls its own plugin's REST routes. test-rest-calls.py builds and checks it
alongside the two editor examples, before the site starts. The browser steps
are in rest-calls-playwright.mjs.

Every expected value is written by hand from the examples' source and
WordPress 7.0 behavior.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from concurrent.futures import ThreadPoolExecutor
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/scaffold"))
sys.path.insert(0, str(ROOT / "scripts/examples"))

sys.path.insert(0, str(ROOT / "packages/cli/scripts"))
sys.path.insert(0, str(ROOT / "scripts/lib"))

from parallel_checks import run_checks  # noqa: E402

plugin_production = import_module("test-plugin-production")
plugin_blocks = import_module("test-plugin-blocks")
wp_i18n = import_module("wp_i18n")
display_requests = import_module("test-display-requests")
rest_calls = import_module("test-rest-calls")

COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
SERVICE = "wordpress-mysql"
HOST = "wordpress-mysql"
PLAYWRIGHT_IMAGE = "mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
TRANSLATOR = ("wordpresshx_translator", "wordpresshx-translator-test-only")

# Hand-written: a plugin with editor entries and no block, hook, route or
# setting has the main file with its header, the loader, the generated adapter
# and its hook registration, and the editor extensions script with its
# dependency file; it has no block script. Every plugin has the license file.
PLUGIN_FILES = (
    "includes/Bootstrap.php",
    "includes/PrivateBridge.php",
    "includes/autoload.php",
    "includes/register-adapters.php",
    "editor/extensions.asset.php",
    "editor/extensions.js",
    "third-party-licenses.txt",
)

# The dependency file @wordpress/scripts writes, published unchanged.
ASSET = re.compile(r"^<\?php return array\('dependencies' => array\((?P<deps>(?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), 'version' => '(?P<version>[0-9a-f]{20})'\);\n$")

EXAMPLES = (
    {
        "directory": "examples/editor-sidebar",
        "slug": "todo-readiness",
        "name": "Todo Studio Readiness",
        "adapter": "Todo\\Readiness\\PrivateBridge",
        # Editor.sidebar(Runway.render, ...): the plugin slug and the view's class name.
        "sidebar": "todo-readiness-runway",
        # Runway uses Button, PanelBody and ToggleControl (wp-components), useState
        # (wp-element) and tr (wp-i18n); EditorSidebar uses registerPlugin
        # (wp-plugins), PluginSidebar and PluginSidebarMoreMenuItem (wp-editor)
        # and useSelect (wp-data); the TSX uses the automatic JSX runtime.
        "dependencies": ["react-jsx-runtime", "wp-components", "wp-data", "wp-editor", "wp-element", "wp-i18n", "wp-plugins"],
        "playwright": "editor-sidebar-playwright.mjs",
    },
    {
        "directory": "examples/todo-data-store-lab",
        "slug": "todo-lab",
        "name": "Todo Data-Store Lab",
        "adapter": "Todo\\Lab\\PrivateBridge",
        "sidebar": "todo-lab-todo-panel",
        # The same, without useState: the store goes through @wordpress/data.
        "dependencies": ["react-jsx-runtime", "wp-components", "wp-data", "wp-editor", "wp-i18n", "wp-plugins"],
        "playwright": "todo-data-store-lab-playwright.mjs",
    },
)

# The plugin of test-rest-calls.py, as `install` checks it: its name is the slug in words.
REST_CALLS = {"slug": rest_calls.SLUG, "name": "Recipe Desk", "adapter": "Recipe\\Desk\\PrivateBridge"}

# The sidebar example's title, and its German translation in the test's
# language-pack file.
SIDEBAR_TITLE = "Todo Studio readiness"
GERMAN_TITLE = "Todo-Studio-Bereitschaft"

# Hand-written from examples/editor-sidebar: the messages wp i18n make-pot must
# find in its editor script, the sidebar's title and Runway's tr texts.
SIDEBAR_MESSAGES = {
    (None, SIDEBAR_TITLE, None),
    (None, "A typed publishing runway beside the work\u2014not another settings maze.", None),
    (None, "Before this ships", None),
    (None, "A second set of eyes is now part of the runway.", None),
    (None, "Publish without an editorial handoff.", None),
    (None, "Require editorial review", None),
    (None, "Current pace", None),
    (None, "Change pace", None),
}
SIDEBAR_GERMAN_PO = ROOT / "scripts/examples/todo-readiness-de_DE.po"


def translate_sidebar(plugin: Path, scratch: Path) -> dict[str, object]:
    """make-pot on the sidebar plugin finds exactly SIDEBAR_MESSAGES; the German translation becomes its script's JSON file."""
    work = scratch / "sidebar-translation"
    shutil.copytree(plugin, work / "todo-readiness")
    entries, _, pot = wp_i18n.make_pot(work, "todo-readiness")
    require(set(entries) == SIDEBAR_MESSAGES, f"make-pot found other messages:\n  missing {sorted(SIDEBAR_MESSAGES - set(entries), key=str)}\n  extra {sorted(set(entries) - SIDEBAR_MESSAGES, key=str)}")
    compiled = wp_i18n.translate(work, pot, SIDEBAR_GERMAN_PO, "todo-readiness")
    # load_script_textdomain() names a plugin script's file after the md5 of its path inside the plugin folder.
    expected = [work / "compiled" / ("todo-readiness-de_DE-" + hashlib.md5(b"editor/extensions.js").hexdigest() + ".json")]
    require(compiled["json"] == expected, f"make-json wrote {compiled['json']}, not {expected}")
    return {"messages": len(entries), "json": expected[0]}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def copy_source(directory: str, destination: Path) -> Path:
    """Copy the example's tracked and untracked-but-not-ignored files, as a fresh clone would have them."""
    listed = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", directory],
        check=True,
        capture_output=True,
    ).stdout.decode()
    files = [Path(name) for name in listed.split("\0") if name and (ROOT / name).is_file()]
    require(Path(directory) / "wordpress-hx.json" in files, f"{directory} is not a wphx project: {files}")
    project = destination / Path(directory).name
    for name in files:
        target = project / name.relative_to(directory)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, target)
    return project


def build_example(runtime: object, example: dict[str, object], scratch: Path) -> dict[str, object]:
    project = copy_source(str(example["directory"]), scratch)
    documents = runtime.command(project, "build")
    require(any(value.get("event") == "build-published" for value in documents), f"{example['slug']} did not publish: {documents}")
    stages = {value["stage"]: value["status"] for value in documents if value.get("event") in ("stage-completed", "stage-skipped")}
    require(stages["browser-emission"] == "passed" and stages["asset-build"] == "passed", f"{example['slug']} stages: {stages}")
    slug = str(example["slug"])
    plugin = project / "build/wordpress" / slug
    published = sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file())
    require(published == sorted((f"{slug}.php", *PLUGIN_FILES)), f"{slug} published {published}")
    plugin_production.assert_public_plugin_permissions(plugin)
    entries = plugin_blocks.assert_package_holds(project, slug, published)
    match = ASSET.match((plugin / "editor/extensions.asset.php").read_text(encoding="utf-8"))
    require(match is not None, f"{slug} extensions.asset.php is not the @wordpress/scripts dependency file")
    dependencies = [] if match["deps"] == "" else [value[1:-1] for value in match["deps"].split(", ")]
    require(dependencies == example["dependencies"], f"{slug} editor extensions script depends on {dependencies}")
    if slug == "todo-readiness":
        check_editor_configuration(project)
    return {"project": project, "plugin": plugin, "package": project / "dist" / f"{slug}.zip", "zipEntries": entries}


def check_editor_configuration(project: Path) -> None:
    """
    The editor configuration that `wphx build` wrote for a plugin with a sidebar and no block (IdeConfiguration),
    asked as the VS Code Haxe extension asks (test-display-requests.py). It is the block script's compile, which
    checks that the plan's blocks are declared; the configuration has no plan, so diagnostics of the whole compile
    (the extension's "Run Global Diagnostics") must report no error, also not WPHX7005 in wordpresshx/EditorEntry.hx.
    Completion in the sidebar's view lists the members of genes.react.State, written here by hand from its source.
    """
    # Haxe names files by the resolved path; macOS reaches temporary directories through a link.
    project = project.resolve()
    view = project / "src/todo/readiness/editor/Runway.hx"
    requests = display_requests.Requests()
    editor = display_requests.Compile("haxe", lambda retype: [".wphx/runtime/ide/editor.hxml"], project, view)
    # No `file`: diagnostics of every module of the compile. Haxe 4.3.7 also lists an error of its own eval
    # standard library there, so only errors in files below the project root, the API copy included, count.
    answer = requests.run(editor, json.dumps({"jsonrpc": "2.0", "id": 1, "method": "display/diagnostics", "params": {}}))
    try:
        entries = json.loads(answer.stderr)["result"]["result"]
        errors = [
            item["args"]
            for entry in entries
            if entry["file"] is not None and Path(entry["file"]).resolve().is_relative_to(project)
            for item in entry["diagnostics"]
            if item["severity"] == 1
        ]
        output = ""
    except (json.JSONDecodeError, KeyError, TypeError):
        errors, output = None, (answer.stdout + answer.stderr)[:600]
    requests.expect("editor configuration of a plugin without blocks: global diagnostics find no error", errors, [], output)
    source = view.read_text(encoding="utf-8")
    requests.completion(
        editor, "editor configuration: completion on a sidebar view's state", source.index("reviewState.value;") + len("reviewState."), {"set", "update", "value"}
    )
    require(not requests.failures, "editor configuration of todo-readiness:\n" + "\n".join(requests.failures))


def lint_php(plugin: Path) -> int:
    """`php -l` on every PHP file of the plugin, on the pinned PHP 7.4 floor and 8.4 images."""
    images = json.loads((ROOT / "docker/images.lock.json").read_text(encoding="utf-8"))["images"]
    files = sorted(path.relative_to(plugin).as_posix() for path in plugin.rglob("*.php"))
    for image in (images["php74Floor"]["reference"], images["php84Cli"]["reference"]):
        for name in files:
            result = subprocess.run(
                ["docker", "run", "--rm", "--network", "none", "--mount", f"type=bind,src={plugin},dst=/plugin,readonly", image, "php", "-l", f"/plugin/{name}"],
                text=True,
                capture_output=True,
                check=False,
            )
            require(result.returncode == 0, f"{name} fails php -l on {image}:\n{result.stdout}{result.stderr}")
    return len(files)


def build(cli: Path, scratch: Path) -> dict[str, dict[str, object]]:
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    built: dict[str, dict[str, object]] = {}
    # Every build has its own folder, so they all run at the same time.
    with ThreadPoolExecutor() as pool:
        builds = [
            [pool.submit(build_example, runtime, example, scratch / str(example["slug"]) / copy) for copy in ("first", "second")]
            for example in EXAMPLES
        ]
    for example, both in zip(EXAMPLES, builds):
        slug = str(example["slug"])
        first, second = (one.result() for one in both)
        require(Path(first["package"]).read_bytes() == Path(second["package"]).read_bytes(), f"two builds of {slug} differ")
        first["phpFiles"] = lint_php(Path(first["plugin"]))
        built[slug] = first
    # The ZIPs that the site installs hold no secret.
    subprocess.run([sys.executable, str(ROOT / "scripts/security/scan-built-zips.py"), *(str(example["package"]) for example in built.values())], check=True)
    built["todo-readiness"]["translation"] = translate_sidebar(Path(built["todo-readiness"]["plugin"]), scratch)
    adapter = (built["todo-readiness"]["plugin"] / "includes/PrivateBridge.php").read_text()
    expected = (ROOT / "scripts/examples/expected/todo-readiness-PrivateBridge.php").read_text()
    require(adapter == expected, f"the editor-sidebar adapter differs from the reviewed golden:\n{adapter}")
    # wphx test exits with 0 only when every test passed, here on each target: the editor runs the reducer as JavaScript.
    runtime.command(built["todo-lab"]["project"], "test", "--targets", "interp,php,node")
    return built


class Site:
    """A fresh WordPress 7.0/MySQL site from the repository's pinned images."""

    def __init__(self) -> None:
        self.project = f"wordpresshx-editor-examples-{os.getpid()}"
        self.compose = ["docker", "compose", "--project-name", self.project, "--file", str(COMPOSE_FILE), "--profile", "mysql"]

    def run(self, *arguments: str) -> str:
        result = subprocess.run([*self.compose, *arguments], text=True, stdout=subprocess.PIPE, stderr=sys.stderr, check=False)
        if result.returncode != 0:
            raise SystemExit(f"docker compose {' '.join(arguments)} exited {result.returncode}:\n{result.stdout}")
        return result.stdout

    def php(self, *arguments: str, user: str | None = None) -> tuple[str, object]:
        """Run PHP in the WordPress container; return what it printed before its last line, and the last line as JSON."""
        as_user = ["--user", user] if user else []
        output = self.run("exec", "--no-TTY", *as_user, SERVICE, "php", *arguments).rstrip("\n")
        before, _, last = output.rpartition("\n")
        return before, json.loads(last)

    def start(self) -> None:
        subprocess.run([sys.executable, str(ROOT / "scripts/docker/check-image-lock.py")], check=True, stdout=sys.stderr)
        self.down()
        subprocess.run(["bash", str(ROOT / "scripts/ci/fetch.sh"), *self.compose, "pull", "mysql", SERVICE], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/verify-distribution.py")], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/start-containers.py"), *self.compose, "up", "--detach", "--wait", "--wait-timeout", "180", "mysql", SERVICE], check=True, stdout=sys.stderr)
        exec_prefix = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", SERVICE])
        subprocess.run(
            ["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 120 {exec_prefix}"],
            check=True,
        )

    def copy(self, source: Path, destination: str) -> None:
        self.run("cp", str(source), f"{SERVICE}:{destination}")

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], capture_output=True, check=False)


def install(site: Site, example: dict[str, object], package: Path) -> None:
    slug = str(example["slug"])
    plugin = f"{slug}/{slug}.php"
    with zipfile.ZipFile(package) as archive:
        files = {name.removeprefix(f"{slug}/"): hashlib.sha256(archive.read(name)).hexdigest() for name in archive.namelist()}
    site.copy(package, f"/opt/wordpresshx/{slug}.zip")
    html, installed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{slug}.zip", "ziparchive", user="www-data")
    # Plugin_Upgrader::install_strings: the message the upload screen shows after a successful install.
    require("<p>Plugin installed successfully.</p>" in html, html)
    require(
        installed
        == {
            "canUploadPlugins": True,
            "error": None,
            "files": files,
            "name": example["name"],
            "pclZipLoaded": False,
            "plugin": plugin,
            "result": True,
            "zipArchiveAvailable": True,
        },
        f"unexpected install of {slug}: {installed!r}",
    )
    bootstrap = str(example["adapter"]).replace("PrivateBridge", "Bootstrap")
    _, activation = site.php("/opt/wordpresshx/activate-plugin.php", plugin, bootstrap)
    require(
        activation.get("active") is True and activation.get("error") is None and activation.get("outputBytes") == 0,
        f"{slug} did not activate cleanly: {activation!r}",
    )


def check_script(site: Site, example: dict[str, object]) -> dict[str, object]:
    slug = str(example["slug"])
    handle = f"wphx-{slug}-editor-extensions"
    _, post = site.php("/opt/wordpresshx/editor-examples-wordpress.php", "script", slug, str(example["adapter"]), "post")
    require(
        post
        == {
            # The asset file's dependencies, as wp_enqueue_script received them.
            "deps": example["dependencies"],
            "enqueued": True,
            # 'in_footer' => true puts the script in group 1.
            "footer": 1,
            # One handle for the file.
            "handlesForTheFile": [handle],
            # add_action's default priority, 10, as the generated register-adapters.php passes it.
            "hookedOnEditorAssets": 10,
            "src": f"http://{HOST}/wp-content/plugins/{slug}/editor/extensions.js",
            # The bundle depends on wp-i18n, so the plugin's translations are attached, with the slug as the text domain.
            "textdomain": slug,
        },
        f"unexpected editor extensions script of {slug}: {post!r}",
    )
    _, widgets = site.php("/opt/wordpresshx/editor-examples-wordpress.php", "script", slug, str(example["adapter"]), "widgets")
    # Beside wp-edit-widgets the adapter neither registers nor enqueues the script, which needs wp-editor.
    require(
        widgets
        == {"deps": None, "enqueued": False, "footer": None, "handlesForTheFile": [], "hookedOnEditorAssets": 10, "src": None, "textdomain": None},
        f"the editor extensions script of {slug} was enqueued in a widgets editor: {widgets!r}",
    )
    return {"handle": handle, "dependencies": len(post["deps"]), "widgetsEditor": "skipped"}


def run_playwright(site: Site, scratch: Path, script: str, arguments: list[str]) -> dict[str, object]:
    tooling = scratch / "playwright"
    tooling.mkdir(exist_ok=True)
    for source in (ROOT / "scripts/examples" / script, ROOT / "scripts/testing/accessibility.mjs"):
        shutil.copyfile(source, tooling / source.name)
    evidence = f"/work/tooling/{script}.json"
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", f"{site.project}_default", "--ipc=host",
            "--mount", f"type=bind,src={tooling},dst=/work/tooling",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", script, f"http://{HOST}", *arguments, evidence,
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"{script} exited {result.returncode} (137 means the container was killed)")
    document = json.loads((tooling / f"{script}.json").read_text())
    require(document.get("outcome") == "passed", f"{script} failed: {document!r}")
    return document


def remove(site: Site, slug: str) -> None:
    _, removed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", f"{slug}/{slug}.php", user="www-data")
    require(
        removed.get("deleted") is True and removed.get("directoryExists") is False and removed.get("error") is None,
        f"unexpected removal of {slug}: {removed!r}",
    )


def run(cli: Path) -> dict[str, object]:
    started = time.monotonic()
    seconds: dict[str, int] = {}

    def lap(phase: str) -> None:
        seconds[phase] = round(time.monotonic() - started) - sum(seconds.values())

    with tempfile.TemporaryDirectory(prefix="wordpresshx-editor-examples-") as raw:
        scratch = Path(raw).resolve()
        # The two suites share only the compiled CLI and SDK. Each owns its projects
        # and runs its edits in order. Wait for both before starting the shared site.
        built, rest_calls_package = run_checks([
            lambda: build(cli, scratch),
            lambda: rest_calls.check(cli, scratch / "rest-calls"),
        ])
        lap("build")
        site = Site()
        try:
            site.start()
            _, installed_site = site.php("/opt/wordpresshx/install.php")
            require(installed_site == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {installed_site!r}")
            for helper in ("scripts/scaffold/plugin-zip-wordpress.php", "compiler/wordpress/runtime/activate-plugin.php", "scripts/examples/editor-examples-wordpress.php"):
                site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
            _, prepared = site.php("/opt/wordpresshx/editor-examples-wordpress.php", "prepare", *TRANSLATOR)
            require(
                prepared.get("home") == f"http://{HOST}" and prepared.get("translatorLocale") == "de_DE" and prepared.get("wordpressVersion") == "7.0",
                f"unexpected site preparation: {prepared!r}",
            )
            # Where WordPress.org language packs put a plugin's translations.
            translation = built["todo-readiness"]["translation"]
            site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/languages/plugins")
            site.copy(Path(translation["json"]), "/var/www/html/wp-content/languages/plugins/" + Path(translation["json"]).name)
            lap("wordpressStart")
            results: dict[str, object] = {}
            for example in EXAMPLES:
                slug = str(example["slug"])
                install(site, example, Path(built[slug]["package"]))
                registration = check_script(site, example)
                arguments = [str(prepared["postId"]), str(prepared["pageId"]), str(example["sidebar"]), slug]
                if slug == "todo-readiness":
                    arguments += [*TRANSLATOR, str(prepared["translatorPostId"]), GERMAN_TITLE]
                evidence = run_playwright(site, scratch, str(example["playwright"]), arguments)
                remove(site, slug)
                results[slug] = {
                    "zipEntries": built[slug]["zipEntries"],
                    "phpLint": {"files": built[slug]["phpFiles"], "php": ["7.4", "8.4"]},
                    "script": registration,
                    "editor": {key: evidence[key] for key in ("check", "scriptLoad", "germanScriptLoad", "germanPanel", "unregister") if key in evidence},
                    **({"messages": built[slug]["translation"]["messages"]} if "translation" in built[slug] else {}),
                }
                lap(slug)
            install(site, REST_CALLS, rest_calls_package)
            run_playwright(site, scratch, "rest-calls-playwright.mjs", [str(prepared["postId"]), str(prepared["translatorPostId"])])
            remove(site, rest_calls.SLUG)
            lap(rest_calls.SLUG)
        finally:
            site.down()
    return {
        "check": "wordpresshx-editor-examples-v1",
        "examples": results,
        "seconds": {**seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-editor-examples.py <packages/cli/build/wphx.js>")
    print(json.dumps(run(Path(sys.argv[1]).resolve()), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
