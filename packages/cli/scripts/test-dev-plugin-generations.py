#!/usr/bin/env python3
"""Check that each request to the wphx dev site loads one whole plugin generation.

`wphx dev` gives its WordPress site each published plugin generation as a
complete copy below `.wphx/runtime/<site>.plugin/`, names the live copy in the
file `current` there, and the site's reload mu-plugin links
`wp-content/plugins/<slug>` to that copy before WordPress loads plugins
(PluginGenerations, WordPressReloadAdapter). This check runs that code while
requests arrive without pause:

- a small Haxe program (test/plugin-generations) runs the real
  PluginGenerations deploy, as one wphx dev session does, and writes the real
  reload mu-plugin;
- the pinned WordPress image serves the requests with its own Apache, PHP and
  opcache settings, and the mounts that wphx dev gives the site: the copies at
  /opt/wordpresshx/plugin and the mu-plugin directory, both read-only, and
  wp-content in a Docker volume. Its front page is a stand-in for
  wp-settings.php without a database: it loads the mu-plugins, then the active
  plugin, as WordPress 7.0 does (`wp_register_plugin_realpath`, then
  `include_once`);
- the plugin stamps each generation into five files: the main file, a file it
  requires, a helper whose file name changes in each generation, a render file
  that it requires late in the request, and a JSON file that it reads late in
  the request, as WordPress reads block.json.

It requires that every response names one generation in all five files, that
each published generation reaches the requests that start a little later,
that a copy that fails while reading, while writing the copy, or while
replacing `current` leaves the previous generation live and nothing behind,
that replaced copies are removed after their retention time, that a removal
that fails neither fails the publish nor leaves a partial copy under a name a
later publish reuses, and that Apache serves the plugin's static files
through the link. Before that, without Docker, it checks what a browser's
developer tools need to show Haxe: the copy's script names a source map with
the text of the project's files, and the published plugin does not change
(check_developer_tools). Run it as a user other than root, for whom a read-only
folder is read-only. On the earlier wphx, which mounted
build/wordpress/<slug> and replaced its files one at a time, most requests
made during a publish mixed two generations or failed.

    python3 packages/cli/scripts/test-dev-plugin-generations.py
"""

from __future__ import annotations

import json
import os
import shutil
import socket
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
WORDPRESS_IMAGE = (
    "docker.io/library/wordpress@sha256:"
    "9a37e25aa7cb8b01a7a6c9ff0af7b9c0aca1ff78b489dd3756f90142a58d3161"
)
SLUG = "stand"
CONTAINER_ROOT = "/opt/wordpresshx/plugin"
SOURCE_MAPS = f"dist/{SLUG}-source-maps"
PUBLISHES = 16
# Publishes that must fail and leave the previous generation live: the step, what fails, and the plugin
# generation that the step writes to the build folder.
FAILED_PUBLISHES = {
    6: ("the plugin folder holds a symbolic link, which the copy refuses before it writes", 6),
    9: ("the copies' folder is read-only, so the new copy cannot be written", 9),
    12: ("the copies' folder is read-only, so the file that names the live copy cannot be replaced", 10),
}
RETENTION_MS = 1500
CLIENTS = 8
VISIBLE_WITHIN = 2.0  # seconds after a deploy returns, every new request runs that generation

FRONT_PAGE = r"""<?php
// A stand-in for wp-settings.php without a database: load the must-use
// plugins, then the active plugin, the way WordPress 7.0 does.
define('ABSPATH', '/var/www/html/');
define('WP_CONTENT_DIR', ABSPATH . 'wp-content');
define('WP_PLUGIN_DIR', WP_CONTENT_DIR . '/plugins');
define('WPMU_PLUGIN_DIR', WP_CONTENT_DIR . '/mu-plugins');
// The reload mu-plugin registers WordPress hooks; this stand-in runs none of them.
function add_action(string $hook, callable $callback, int $priority = 10): bool { return true; }
foreach (glob(WPMU_PLUGIN_DIR . '/*.php') as $mu_plugin) {
    include_once $mu_plugin;
}
header('Content-Type: application/json');
$plugin = WP_PLUGIN_DIR . '/' . getenv('WPHX_DEV_PLUGIN_ENTRY');
if (!file_exists($plugin)) {
    echo json_encode(['error' => 'plugin main file is missing']);
    exit;
}
$GLOBALS['wp_plugin_paths'][dirname($plugin)] = dirname(realpath($plugin)); // wp_register_plugin_realpath()
include_once $plugin;
$result = ['main' => STAND_MAIN, 'required' => stand_required(), 'helper' => stand_helper()];
usleep(random_int(0, 3000)); // the rest of the request, while a newer generation may be published
$result['render'] = stand_render();
$result['json'] = stand_json();
$result['folder'] = $GLOBALS['wp_plugin_paths'][dirname($plugin)];
echo json_encode($result);
"""


def plugin_files(generation: int) -> dict[str, str]:
    marker = f"g{generation}"
    return {
        f"{SLUG}.php": (
            "<?php\n/**\n * Plugin Name: Stand\n */\n"
            f"const STAND_MAIN = '{marker}';\n"
            "require_once __DIR__ . '/includes/required.php';\n"
            f"require_once __DIR__ . '/includes/helper-{generation}.php';\n"
            "function stand_render() { return require __DIR__ . '/render.php'; }\n"
            "function stand_json() { return json_decode(file_get_contents(__DIR__ . '/block.json'), true)['marker']; }\n"
        ),
        "includes/required.php": f"<?php\nfunction stand_required() {{ return '{marker}'; }}\n",
        f"includes/helper-{generation}.php": f"<?php\nfunction stand_helper() {{ return '{marker}'; }}\n",
        "render.php": f"<?php\nreturn '{marker}';\n",
        "block.json": json.dumps({"marker": marker}) + "\n",
    }


def write_plugin(folder: Path, generation: int) -> None:
    """What a publish leaves in build/wordpress/<slug>/: exactly this generation's files."""
    if folder.exists():
        shutil.rmtree(folder)
    for relative, text in plugin_files(generation).items():
        path = folder / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)


def lix_haxe() -> str:
    lix = shutil.which("lix")
    if lix is None:
        raise SystemExit("this check requires lix on PATH")
    # The Haxe shim next to lix, which uses the Haxe and libraries that packages/cli pins.
    return str(Path(lix).parent.resolve() / "haxe")


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def docker(*arguments: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["docker", *arguments], text=True, capture_output=True, check=check)


def fetch(url: str) -> dict[str, object]:
    try:
        with urllib.request.urlopen(url, timeout=10) as response:
            return json.loads(response.read())
    except urllib.error.HTTPError as error:
        return {"error": f"HTTP {error.code}"}
    except (OSError, ValueError) as error:
        return {"error": repr(error)}


class Deployer:
    """The test program's deploy loop: one PluginGenerations, as in one wphx dev session."""

    def __init__(self, program: Path, generations: Path, project: Path, folder: str) -> None:
        self.process = subprocess.Popen(
            ["node", str(program), "deploy", str(generations), str(project), folder, SOURCE_MAPS, str(RETENTION_MS)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            text=True,
        )

    def deploy(self) -> str:
        assert self.process.stdin is not None and self.process.stdout is not None
        self.process.stdin.write("deploy\n")
        self.process.stdin.flush()
        reply = self.process.stdout.readline().strip()
        assert reply, "the deploy program ended"
        return reply

    def close(self) -> None:
        if self.process.stdin is not None:
            self.process.stdin.close()
        self.process.wait(timeout=10)


def generation_of(response: dict[str, object]) -> int:
    return int(str(response["main"])[1:])


def assert_complete(copy: Path, generation: int) -> None:
    """A copy holds exactly that generation's files, readable by the container's web server."""
    assert sorted(str(path.relative_to(copy)) for path in copy.rglob("*") if path.is_file()) == sorted(plugin_files(generation)), copy.name
    for relative, text in plugin_files(generation).items():
        assert (copy / relative).read_text() == text, (copy.name, relative)
    for path in [copy, *copy.rglob("*")]:
        assert (path.stat().st_mode & 0o777) == (0o755 if path.is_dir() else 0o644), path


def check_developer_tools(program: Path, root: Path) -> None:
    """The site's copy of a plugin with two scripts, one with a source map."""
    project = root / "tools-project"
    plugin = project / f"build/wordpress/{SLUG}"
    script, extensions = "(()=>{throw 1})();", "(()=>{})();"
    haxe = 'class Größe {\n\t// a "comment"\n}\n'
    source_map = {
        "version": 3, "file": "editor.js", "names": ["größe"], "mappings": "AAAA,OCAA",
        "sources": ["wphx://_sdk/Std.hx", f"wphx://{SLUG}/src/Site.hx", f"wphx://{SLUG}/src/Gone.hx", "wphx://_packages/kit/index.js"],
        "x_wordpresshx": {"plugin": SLUG, "script": "editor/editor.js", "version": "0" * 20},
    }
    files = {
        f"build/wordpress/{SLUG}/{SLUG}.php": "<?php\n",
        f"build/wordpress/{SLUG}/editor/editor.js": script,
        f"build/wordpress/{SLUG}/editor/extensions.js": extensions,
        f"{SOURCE_MAPS}/editor/editor.js.map": json.dumps(source_map) + "\n",
        "src/Site.hx": haxe,
    }
    for name, text in files.items():
        (project / name).parent.mkdir(parents=True, exist_ok=True)
        (project / name).write_text(text, encoding="utf-8")
    generations = project / ".wphx/runtime/site.plugin"
    generations.parent.mkdir(parents=True)
    deployer = Deployer(program, generations, project, f"build/wordpress/{SLUG}")
    try:
        first = deployer.deploy()
        copy = generations / first
        assert sorted(str(path.relative_to(copy)) for path in copy.rglob("*") if path.is_file()) == [
            "editor/editor.js", "editor/editor.js.map", "editor/extensions.js", f"{SLUG}.php"], first
        # The comment is on a line of its own, so no place in the script moves.
        assert (copy / "editor/editor.js").read_text() == script + "\n//# sourceMappingURL=editor.js.map\n"
        assert (copy / "editor/extensions.js").read_text() == extensions
        shown = json.loads((copy / "editor/editor.js.map").read_text(encoding="utf-8"))
        assert shown == {**source_map, "sourcesContent": [None, haxe, None, None], "ignoreList": [0, 3]}, shown
        # Another text of a source is another copy, although the plugin's own files are the same.
        (project / "src/Site.hx").write_text(haxe + "\n", encoding="utf-8")
        assert deployer.deploy() != first
        # The published plugin and its map are as the build wrote them.
        for name, text in files.items():
            assert name == "src/Site.hx" or (project / name).read_text(encoding="utf-8") == text, name
        assert sum(path.is_file() for path in plugin.rglob("*")) == 3
    finally:
        deployer.close()


def run(root: Path) -> dict[str, object]:
    program = root / "program/main.js"
    # PluginGenerations uses the compile server's session, which reaches most of wphx: the class paths of profiles/wphx.hxml.
    sources = ["src", "project-api", "../../compiler/reflaxe.php/src", "../../compiler/wordpress/src", "../hxx/src", "../build/src", "test/plugin-generations/src"]
    compiled = subprocess.run(
        [
            lix_haxe(), "-D", "no-deprecation-warnings", "-lib", "genes-ts", "-lib", "hxnodejs",
            *(part for source in sources for part in ("-cp", source)), "-main", "plugingenerations.Main", "-js", str(program),
        ],
        cwd=PACKAGE,
        capture_output=True,
        text=True,
    )
    assert compiled.returncode == 0, "the test program does not compile:\n" + compiled.stderr
    check_developer_tools(program, root)
    project = root / "project"
    plugin_folder = f"build/wordpress/{SLUG}"
    runtime = project / ".wphx/runtime"
    generations = runtime / "site.plugin"
    mu_plugins = runtime / "site.mu-plugins"
    mu_plugins.mkdir(parents=True)
    subprocess.run(["node", str(program), "adapter", str(mu_plugins / "wordpresshx-dev-reload.php")], check=True)
    front_page = root / "index.php"
    front_page.write_text(FRONT_PAGE)

    write_plugin(project / plugin_folder, 0)
    deployer = Deployer(program, generations, project, plugin_folder)
    names = {0: deployer.deploy()}
    assert names[0].startswith("g-"), names[0]

    container = "wphx-plugin-generations-" + os.urandom(4).hex()
    volume = container + "-content"
    port = free_port()
    results: list[tuple[float, dict[str, object]]] = []
    stop = threading.Event()
    lock = threading.Lock()
    try:
        docker(
            "run", "--detach", "--name", container, "--publish", f"127.0.0.1:{port}:80",
            "--env", f"WPHX_DEV_PLUGIN_ENTRY={SLUG}/{SLUG}.php",
            "--env", "WPHX_DEV_RELOAD_CLIENT=http://127.0.0.1:9/client.js",
            "--env", "WPHX_DEV_RELOAD_EVENTS=http://127.0.0.1:9/events",
            "--mount", f"type=bind,src={front_page},dst=/var/www/html/index.php,readonly",
            "--mount", f"type=volume,src={volume},dst=/var/www/html/wp-content",
            "--mount", f"type=bind,src={mu_plugins},dst=/var/www/html/wp-content/mu-plugins,readonly",
            "--mount", f"type=bind,src={generations},dst={CONTAINER_ROOT},readonly",
            WORDPRESS_IMAGE,
        )
        # A kept site that an earlier wphx bind-mounted the plugin into holds the empty mount folder.
        docker("exec", container, "mkdir", "-p", f"/var/www/html/wp-content/plugins/{SLUG}")
        url = f"http://127.0.0.1:{port}/"
        deadline = time.monotonic() + 60
        first = fetch(url)
        while "error" in first:
            assert time.monotonic() < deadline, first
            time.sleep(0.2)
            first = fetch(url)
        assert first.get("main") == "g0", first

        def client() -> None:
            while not stop.is_set():
                started = time.monotonic()
                response = fetch(url)
                with lock:
                    results.append((started, response))

        threads = [threading.Thread(target=client) for _ in range(CLIENTS)]
        for thread in threads:
            thread.start()
        time.sleep(1.0)
        deployed: dict[int, float] = {}  # when each deploy returned
        failures: list[str] = []
        last_live = 0
        for step in range(1, PUBLISHES + 1):
            failure = FAILED_PUBLISHES.get(step)
            write_plugin(project / plugin_folder, step if failure is None else failure[1])
            if failure is None:
                names[step] = deployer.deploy()
                deployed[step] = time.monotonic()
                last_live = step
                time.sleep(0.4)
                continue
            if step == 6:
                os.symlink("render.php", project / plugin_folder / "linked.php")
            else:
                if step == 12:
                    assert (generations / names[failure[1]]).is_dir(), "the copy of that generation should still exist"
                generations.chmod(0o555)
            try:
                reply = deployer.deploy()
            finally:
                generations.chmod(0o755)
            assert reply.startswith("failed "), (failure[0], reply)
            assert (generations / "current").read_text() == names[last_live] + "\n", failure[0]
            assert not [path.name for path in generations.iterdir() if path.name.startswith(".")], failure[0]
            failures.append(reply)
            time.sleep(0.4)
        time.sleep(VISIBLE_WITHIN + 1.5)
        stop.set()
        for thread in threads:
            thread.join()

        def started_between(start: float, end: float) -> list[dict[str, object]]:
            return [response for started, response in results if start <= started < end]

        mixed = [
            response
            for _, response in results
            if "error" in response
            or len({response[key] for key in ("main", "required", "helper", "render", "json")}) != 1
            or not str(response["folder"]).startswith(CONTAINER_ROOT + "/g-")
        ]
        assert not mixed, f"{len(mixed)} of {len(results)} requests did not run one whole generation: {mixed[:5]}"
        # Each deploy reaches every request that starts a little later.
        for generation, at in deployed.items():
            seen = {generation_of(response) for response in started_between(at + VISIBLE_WITHIN, float("inf"))}
            assert seen and min(seen) >= generation, f"g{generation} was not live {VISIBLE_WITHIN} s after its deploy: {sorted(seen)}"

        # No request ran a generation whose publish failed.
        served = {generation_of(response) for _, response in results}
        assert not served & {6, 9}, sorted(served)
        settled = started_between(deployed[PUBLISHES] + VISIBLE_WITHIN, float("inf"))
        assert settled, "no request started after the last generation had become live"
        assert {response["folder"] for response in settled} == {f"{CONTAINER_ROOT}/{names[PUBLISHES]}"}, settled[:3]

        live = names[PUBLISHES]
        assert (generations / "current").read_text() == live + "\n"
        link = docker("exec", container, "readlink", f"/var/www/html/wp-content/plugins/{SLUG}").stdout.strip()
        assert link == f"{CONTAINER_ROOT}/{live}", link
        # No temporary link is left in the plugins folder, only the lock that the link changes take.
        listing = docker("exec", container, "ls", "-A", "/var/www/html/wp-content/plugins").stdout.split()
        assert SLUG in listing and f".{SLUG}.lock" in listing, listing
        assert not [name for name in listing if name.startswith(".") and name != f".{SLUG}.lock"], listing
        # Apache serves the plugin's static files through the link, from the live copy.
        with urllib.request.urlopen(f"{url}wp-content/plugins/{SLUG}/block.json", timeout=10) as response:
            assert json.loads(response.read()) == {"marker": f"g{PUBLISHES}"}
        # Each copy replaced more than the retention time before the last deploy is gone; the copy it replaced remains.
        kept = sorted(path.name for path in generations.iterdir())
        assert names[PUBLISHES - 1] in kept and live in kept, kept
        assert names[0] not in kept and names[1] not in kept, kept
        assert not [name for name in kept if name.startswith(".")], kept
        for generation, name in names.items():
            if name in kept:
                assert_complete(generations / name, generation)
        replaced_kept = len([name for name in kept if name.startswith("g-")]) - 1

        # A copy whose removal fails: the publish that removes it still succeeds, and the copy loses its name
        # first, so that a later publish of the same files writes a complete copy again.
        stubborn = generations / names[PUBLISHES - 1] / "includes"
        stubborn.chmod(0o555)
        write_plugin(project / plugin_folder, PUBLISHES + 1)
        try:
            names[PUBLISHES + 1] = deployer.deploy()
            assert names[PUBLISHES + 1].startswith("g-"), names[PUBLISHES + 1]
            assert (generations / "current").read_text() == names[PUBLISHES + 1] + "\n"
            assert not (generations / names[PUBLISHES - 1]).exists()
            leftovers = [path for path in generations.iterdir() if path.name.startswith(".remove-")]
            assert len(leftovers) == 1, leftovers
        finally:
            for path in generations.glob(".remove-*/includes"):
                path.chmod(0o755)
            if stubborn.exists():
                stubborn.chmod(0o755)
        write_plugin(project / plugin_folder, PUBLISHES - 1)
        assert deployer.deploy() == names[PUBLISHES - 1]
        assert_complete(generations / names[PUBLISHES - 1], PUBLISHES - 1)
        assert not [path.name for path in generations.iterdir() if path.name.startswith(".")]
        reverted = fetch(url)
        assert reverted.get("main") == f"g{PUBLISHES - 1}" and reverted.get("json") == f"g{PUBLISHES - 1}", reverted
        return {
            "requests": len(results),
            "publishes": PUBLISHES - len(FAILED_PUBLISHES),
            "failedPublishes": failures,
            "replacedCopiesKept": replaced_kept,
        }
    finally:
        stop.set()
        deployer.close()
        docker("rm", "--force", "--volumes", container, check=False)
        docker("volume", "rm", "--force", volume, check=False)


def main() -> None:
    if os.geteuid() == 0:
        raise SystemExit("run this check as a user other than root: it makes folders read-only to make copies fail")
    parent = Path(tempfile.gettempdir()).resolve()
    root = Path(tempfile.mkdtemp(prefix="wordpresshx-plugin-generations.", dir=parent))
    try:
        summary = run(root)
    finally:
        shutil.rmtree(root, ignore_errors=True)
    print("each request ran one whole plugin generation: " + json.dumps(summary, sort_keys=True))


if __name__ == "__main__":
    main()
