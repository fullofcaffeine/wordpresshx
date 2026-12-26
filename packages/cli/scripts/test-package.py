#!/usr/bin/env python3
"""Check that wphx installs from its npm package and builds what the checkout's wphx builds.

    python3 packages/cli/scripts/test-package.py [--dev-site]

`npm --prefix packages/cli run build` must have built wphx. The test makes the
package (pack.sh), installs it with npm outside the checkout, and uses it as a
person with a new computer does: with an empty home folder, so without Haxe,
its libraries, npm's cache or the build tools, and with only the programs that
docs/quick-start.md names (Node, Lix, PHP, curl).

1. The package has no link, no tool of another project, and no path of this
   computer. Each of its files is WordPressHx's or belongs to a project whose
   license text is in third-party-licenses.txt, by the list in OWNERS. After the install its folder is read-only, as npm's global folder
   is for most users of a shared computer, and nothing may change in it.
2. Before `wphx setup`, `wphx new` makes a project and names the command, and
   `wphx build` stops with WPHX1201, which names it too. `wphx doctor` names
   each tool that is missing. None of them downloads anything.
3. `wphx setup` names every program that is missing. When npm's registry does
   not answer, it ends with WPHX1202 and leaves no half-filled folder.
4. After a `wphx setup` that was killed while npm ran, wphx does not take the
   half-filled folder for the tools. The next `wphx setup` removes it and
   installs the tools, also with Composer settings of the user that would leave
   the PHP checks out. A run after that calls no program that downloads. When a
   Haxe library is missing, as after an update of wphx, a build stops too.
   `wphx doctor` then names each tool's folder, and one that no tool of this
   wphx uses.
5. Recipe Cards, a new plugin, a new theme and the Haxe part of
   examples/existing-plugin, which names a PHP file outside its project, built
   with the package and with the checkout's wphx, have the same files in build/
   and dist/, byte for byte; the plugin and theme ZIPs are among them.

With `--dev-site`, which needs Docker: `wphx dev` of the package, whose Docker
files and reload script are in the read-only folder, serves Recipe Cards in
WordPress 7.0. Its REST route answers as Kitchen.convert says, the editor script
names a source map that has the text of the Haxe files, an edit of the Haxe code
shows up in the next answers, and Ctrl-C ends wphx dev with status 130 and
leaves no container.

It needs the network, and about 1 GB of disk space while it runs.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Callable

REPOSITORY = Path(__file__).resolve().parents[3]
CHECKOUT = REPOSITORY / "packages/cli/build/wphx.js"
EXAMPLES = {"recipe-cards": "examples/first-vertical", "corner-shop": "examples/existing-plugin"}
# Whose work the files of the package are, by the start of their path; the longest start counts. Written by hand: a file
# with no owner here fails the test, so that a new library in wphx gets its license into the package.
OURS = "WordPressHx"
OWNERS = {
    **dict.fromkeys(("package.json", "LICENSE", "README.md", "third-party-licenses.txt"), OURS),
    **dict.fromkeys(("build/wphx.js", "build/wordpresshx/", "build/wordpress/hx/", "build/reflaxe/php/"), OURS),
    **dict.fromkeys(("build/browser-sdk/compiler/reflaxe.php/", "build/browser-sdk/packages/"), OURS),
    **{
        f"build/{name}": "Haxe 4.3.7, standard library"
        for name in ("haxe/", "js/Boot.js", *(f"{name}.js" for name in ("EReg", "HxOverrides", "Lambda", "Reflect", "Std", "StringBuf", "StringTools")))
    },
    "build/js/node/": "hxnodejs 10.0.0",
    "build/genes/": "Genes 2.7.1",
}
# A line of each license text. WordPress's and Gutenberg's names and descriptions are inside our files.
NOTICES = {
    "Haxe 4.3.7, standard library": "Copyright (C)2005-2016 Haxe Foundation",
    "hxnodejs 10.0.0": "Copyright (c) 2014 Haxe Foundation",
    "Genes 2.7.1": "Copyright (c) 2019 Ben Merckx",
    "WordPress 7.0": "Copyright 2011-2026 by the contributors",
    "Gutenberg 23.4.0": "Copyright 2016-2026 by the contributors",
}
# Nothing listens there.
NO_REGISTRY = {"npm_config_registry": "http://127.0.0.1:9/", "npm_config_fetch_retries": "0"}


def run(arguments: list[str], cwd: Path, environment: dict[str, str], expected: int = 0) -> str:
    started = time.monotonic()
    result = subprocess.run(arguments, cwd=cwd, env=environment, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    name = " ".join([Path(arguments[0]).name, *arguments[1:3]])
    if result.returncode != expected:
        raise SystemExit(f"{name}: expected exit status {expected}, got {result.returncode}\n{result.stdout[-6000:]}")
    print(f"  {name}: exit status {expected} after {time.monotonic() - started:.0f} s", flush=True)
    return result.stdout


def files(root: Path) -> dict[str, bytes]:
    return {str(path.relative_to(root)): path.read_bytes() for path in sorted(root.rglob("*")) if path.is_file()}


def check_contents(package: Path) -> None:
    with tarfile.open(package) as archive:
        for member in archive.getmembers():
            path = Path(member.name)
            assert member.isfile() and path.parts[0] == "package" and ".." not in path.parts, member.name
            assert not {"node_modules", "vendor", ".git"} & set(path.parts), member.name
            stream = archive.extractfile(member)
            assert stream is not None and str(REPOSITORY).encode() not in stream.read(), f"{member.name} names the checkout"
        names = [name.removeprefix("package/") for name in archive.getnames()]
        notices = archive.extractfile("package/third-party-licenses.txt")
        assert notices is not None
        sections = notices.read().decode().split(f"\n{'=' * 80}\n")
    for name in ("LICENSE", "build/wphx.js"):
        assert name in names, name
    owners = set()
    for name in names:
        starts = [start for start in OWNERS if name == start or (start.endswith("/") and name.startswith(start))]
        assert starts, f"{name}: whose work is it? Add it to OWNERS, and its license to pack.sh"
        owners.add(OWNERS[max(starts, key=len)])
    assert owners == {OURS, *list(NOTICES)[:3]}, owners
    # After the introduction, a heading and a text for each project.
    texts = dict(zip([heading.split("\n")[0] for heading in sections[1::2]], sections[2::2]))
    assert texts.keys() == NOTICES.keys(), list(texts)
    for project, line in NOTICES.items():
        assert line in texts[project], project
    print(f"✓ the package has {len(names)} files in {package.stat().st_size // 1024} KB, and no tool of another project", flush=True)


def make_projects(root: Path, wphx: list[str], environment: dict[str, str], says: str = "") -> list[Path]:
    for name, example in EXAMPLES.items():
        tracked = subprocess.run(["git", "-C", str(REPOSITORY), "ls-files", "-z", "--", example], capture_output=True, check=True)
        for relative in filter(None, tracked.stdout.decode().split("\0")):
            target = root / name / Path(relative).relative_to(example)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPOSITORY / relative, target)
    for kind, name in (("plugin", "plain-news"), ("theme", "plain-look")):
        output = run([*wphx, "new", kind, name], root, environment)
        assert says in output, output
    return [root / name for name in ("recipe-cards", "plain-news", "plain-look", "corner-shop/haxe")]


def kill_during_npm(setup: list[str], cwd: Path, environment: dict[str, str], tools: Path) -> None:
    """Start `wphx setup`, and kill it and npm when npm has a folder to fill."""
    process = subprocess.Popen(setup, cwd=cwd, env=environment, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    try:
        for _ in range(1200):
            if list(tools.glob("bundler-*.unfinished-*/node_modules")):
                break
            assert process.poll() is None, "wphx setup ended before npm had written anything"
            time.sleep(0.1)
        else:
            raise SystemExit("npm wrote nothing in two minutes")
    finally:
        os.killpg(process.pid, signal.SIGKILL)
        process.wait()
    left = [path.name for path in tools.iterdir()]
    assert len(left) == 1 and left[0].endswith(f".unfinished-{process.pid}"), left
    print("  wphx setup: killed while npm ran", flush=True)


def answer(url: str) -> str:
    try:
        with urllib.request.urlopen(url, timeout=30) as response:
            return response.read().decode()
    except (urllib.error.URLError, OSError) as error:
        return str(error)


def check_dev_site(wphx: list[str], project: Path, environment: dict[str, str], scratch: Path) -> None:
    """`wphx dev` with its WordPress site, started from the installed package."""
    log = scratch / "dev.txt"
    runtime = project / ".wphx/runtime"
    with log.open("w") as output:
        process = subprocess.Popen([*wphx, "dev"], cwd=project, env=environment, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)

    def wait_for(found: Callable[[], str | None], what: str, seconds: int) -> str:
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            result = found()
            if result is not None:
                return result
            assert process.poll() is None, f"wphx dev ended before {what}:\n{log.read_text()[-6000:]}"
            time.sleep(1)
        raise SystemExit(f"{what}: not within {seconds} s\n{log.read_text()[-6000:]}")

    def ready() -> str | None:
        line = re.search(r"^✓ wordpress ready at (http://127\.0\.0\.1:[0-9]+)/?$", log.read_text(), re.MULTILINE)
        return line and line.group(1)

    try:
        site = wait_for(ready, "WordPress is ready", 420)
        route = f"{site}/?rest_route=/recipe-cards/v1/convert/250"
        assert answer(route) == '{"grams":250,"ounces":9}', answer(route)
        # What a browser's developer tools read to show Haxe.
        script = f"{site}/wp-content/plugins/recipe-cards/editor/editor.js"
        assert answer(script).endswith("\n//# sourceMappingURL=editor.js.map\n"), answer(script)[-200:]
        shown = json.loads(answer(f"{script}.map"))
        view = "src/recipe/cards/editor/CardEditor.hx"
        assert shown["sourcesContent"][shown["sources"].index(f"wphx://recipe-cards/{view}")] == (project / view).read_text(encoding="utf-8")
        # 9 ounces become 109.
        kitchen = project / "src/recipe/cards/Kitchen.hx"
        source = kitchen.read_text()
        edited = source.replace("ounces: Units.ounces(grams)}", "ounces: Units.ounces(grams) + 100}")
        assert edited != source, "Kitchen.convert is not as this test expects"
        kitchen.write_text(edited)
        wait_for(lambda: "" if answer(route) == '{"grams":250,"ounces":109}' else None, "the site shows the edit", 120)
        [name] = [path.name.removesuffix(".compose.json") for path in runtime.glob("wphx-*.compose.json")]
        containers = ["docker", "ps", "--all", "--quiet", "--filter", f"label=com.docker.compose.project={name}"]
        assert subprocess.run(containers, capture_output=True, text=True, check=True).stdout, "the site has no containers"
        process.send_signal(signal.SIGINT)
        status = process.wait(timeout=120)
        assert status == 130, f"wphx dev ended with status {status} after Ctrl-C\n{log.read_text()[-6000:]}"
        left = subprocess.run(containers, capture_output=True, text=True, check=True).stdout
        assert not left, f"containers after Ctrl-C: {left}"
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        # wphx dev keeps the site's volumes for the next run: this project has none.
        for path in runtime.glob("wphx-*.site.json"):
            subprocess.run(["docker", "compose", "--project-name", path.name.removesuffix(".site.json"), "down", "--volumes", "--remove-orphans"], cwd=scratch, capture_output=True, check=False)
    print("✓ wphx dev of the package serves the plugin in WordPress, and an edit of its Haxe code shows up", flush=True)


def check(scratch: Path, dev_site: bool) -> None:
    home = scratch / "home"
    prefix = scratch / "npm"
    for folder in (home, prefix, scratch / "package", scratch / "checkout"):
        folder.mkdir()
    own = dict(os.environ)
    environment = {name: value for name, value in own.items() if name not in ("XDG_CACHE_HOME", "HAXE_LIBCACHE", "HAXESHIM_LIBCACHE", "HAXE_ROOT", "HAXESHIM_ROOT")}
    environment.update(HOME=str(home), PATH=f"{prefix / 'bin'}{os.pathsep}{own['PATH']}")
    tools = home / ".cache/wordpress-hx/tools"

    package = Path(run(["bash", str(REPOSITORY / "packages/cli/scripts/pack.sh"), str(scratch)], scratch, own).splitlines()[-1])
    check_contents(package)
    run(["npm", "install", "--global", "--prefix", str(prefix), "--no-audit", "--no-fund", str(package)], scratch, environment)
    installed = prefix / "lib/node_modules/@wordpress-hx/cli"
    before = files(installed)
    subprocess.run(["chmod", "-R", "a-w", str(installed)], check=True)
    wphx = [str(prefix / "bin/wphx")]

    # Lix downloads Haxe when something calls `haxe` for the first time.
    haxe = home / "haxe/versions"
    projects = make_projects(scratch / "package", wphx, environment, "wphx: run `wphx setup` before the first build")
    output = run([*wphx, "build"], projects[1], environment, expected=6)
    assert "WPHX1201 [configuration]: the tools that a build runs are not installed" in output and "Run `wphx setup`." in output, output
    output = run([*wphx, "doctor"], projects[1], environment, expected=6)
    for name in ("haxe", "bundler", "php-checks"):
        assert f"✗ setup.{name}: not installed in {home}" in output, output
    assert "✗ compiler.haxe: not run before wphx setup" in output and "fix: Run `wphx setup`." in output, output
    # `lix --version` makes empty folders.
    assert not tools.exists() and not list(haxe.glob("*")) and not (projects[1] / "dist").exists()
    print("✓ before wphx setup, wphx names the command and downloads nothing", flush=True)

    few = scratch / "few-programs"
    few.mkdir()
    for program in ("node", "npm", "lix"):
        found = shutil.which(program)
        assert found is not None, program
        (few / program).symlink_to(Path(found).resolve())
    output = run(["node", str(installed / "build/wphx.js"), "setup"], scratch, {**environment, "PATH": str(few)}, expected=6)
    assert "WPHX1202 [setup]" in output and "Install PHP 8" in output and "Install curl" in output and "Install npm" not in output, output
    output = run([*wphx, "setup"], scratch, {**environment, **NO_REGISTRY}, expected=6)
    assert "WPHX1202 [setup]: the bundler of WordPress could not be installed: npm ended with status" in output, output
    assert "run `wphx setup` again" in output and haxe.is_dir(), output
    assert not list(tools.iterdir()), list(tools.iterdir())
    print("✓ a failed wphx setup says what is missing and leaves no half-filled folder", flush=True)

    kill_during_npm([*wphx, "setup"], scratch, environment, tools)
    output = run([*wphx, "build"], projects[1], environment, expected=6)
    assert "WPHX1201 [configuration]" in output, output
    print(run([*wphx, "setup"], scratch, {**environment, "COMPOSER_NO_DEV": "1"}), end="", flush=True)
    assert len(list(tools.iterdir())) == 2, list(tools.iterdir())
    stubs = scratch / "stubs"
    stubs.mkdir()
    for program in ("lix", "npm", "curl", "php"):
        (stubs / program).write_text('#!/bin/sh\n[ "$1" = --version ]\n')
        (stubs / program).chmod(0o755)
    output = run([*wphx, "setup"], scratch, {**environment, "PATH": f"{stubs}{os.pathsep}{environment['PATH']}"})
    assert "downloading" not in output and "wphx is ready" in output, output
    libraries = home / "haxe/haxe_libraries"
    (libraries / "tink_hxx").rename(libraries / "elsewhere")
    output = run([*wphx, "build"], projects[1], environment, expected=6)
    assert "WPHX1201 [configuration]" in output, output
    (libraries / "elsewhere").rename(libraries / "tink_hxx")
    output = run([*wphx, "doctor"], projects[1], environment)
    assert "Doctor: passed" in output and "setup.other-folders" not in output, output
    for name, folder in (("haxe", haxe.parent), *((path.name.rpartition("-")[0], path) for path in tools.iterdir())):
        assert f"✓ setup.{name}: in {folder}" in output, output
    older = tools / "bundler-0000000000000000"
    older.mkdir()
    output = run([*wphx, "doctor"], projects[1], environment)
    assert f"✓ setup.other-folders: {older}\n" in output, output
    output = run([*wphx, "doctor", "--json"], projects[1], environment)
    assert '"setup.other-folders"' in output and str(home) not in output, output
    older.rmdir()
    print("✓ wphx setup installs the tools, and downloads nothing again", flush=True)

    checkout = make_projects(scratch / "checkout", ["node", str(CHECKOUT)], own)
    for ours, theirs in zip(projects, checkout):
        run([*wphx, "build"], ours, environment)
        run(["node", str(CHECKOUT), "build"], theirs, own)
        for folder in ("build", "dist"):
            left, right = files(ours / folder), files(theirs / folder)
            assert left.keys() == right.keys(), sorted(left.keys() ^ right.keys())
            assert left == right, [name for name in left if left[name] != right[name]]
        name = ours.relative_to(scratch / "package").parts[0]
        archives = [path.name for path in (ours / "dist").glob("*.zip")]
        assert archives == [f"{name}.zip"], archives
        print(f"✓ {name}: the package and the checkout build the same bytes", flush=True)
    if dev_site:
        check_dev_site(wphx, projects[0], environment, scratch)
    assert files(installed) == before, "a command changed the installed package"


def main() -> None:
    if sys.argv[1:] not in ([], ["--dev-site"]):
        raise SystemExit("usage: test-package.py [--dev-site]")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-package-", dir=os.path.realpath(tempfile.gettempdir())) as directory:
        scratch = Path(directory)
        try:
            check(scratch, sys.argv[1:] == ["--dev-site"])
        finally:
            # The read-only folder of the installed package.
            subprocess.run(["chmod", "-R", "u+w", str(scratch)], check=False)


if __name__ == "__main__":
    main()
