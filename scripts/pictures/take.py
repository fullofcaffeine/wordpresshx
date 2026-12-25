#!/usr/bin/env python3
"""Build the examples, install them in WordPress 7.0 and take the README's pictures.

Usage: take.py <packages/cli/build/wphx.js> <output folder>

The site is the one of scripts/examples/test-first-vertical.py. The browser
shares the WordPress container's network, so the site is http://localhost.
A failed picture does not stop the others; the exit status is 1 at the end.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import traceback
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/examples"))
first_vertical = import_module("test-first-vertical")

ROBOTO = Path("/usr/share/fonts/truetype/roboto")
EXAMPLES = {
    "recipe-cards": ("examples/first-vertical", "Recipe\\Cards\\Bootstrap"),
    "todo-readiness": ("examples/editor-sidebar", "Todo\\Readiness\\Bootstrap"),
    "todo-lab": ("examples/todo-data-store-lab", "Todo\\Lab\\Bootstrap"),
}
THEME = "quiet-notes"


def wphx(cli: Path, folder: Path, *arguments: str) -> None:
    subprocess.run(["node", str(cli), *arguments], cwd=folder, check=True)


def error_message(cli: Path, scratch: Path, out: Path) -> None:
    """The terminal output of `wphx check` on Recipe Cards whose /convert route declares no permission."""
    project = scratch / "recipe-cards"
    shutil.copytree(ROOT / "examples/first-vertical", project, ignore=shutil.ignore_patterns("node_modules", "build", "dist"))
    site = project / "src/recipe/cards/Site.hx"
    source = site.read_text(encoding="utf-8")
    declared = 'Rest.get("/convert/{grams}", Public, Kitchen.convert)'
    first_vertical.require(source.count(declared) == 1, "Site.hx declares /convert in another way")
    site.write_text(source.replace(declared, 'Rest.get("/convert/{grams}", Kitchen.convert)'), encoding="utf-8")
    # script(1) gives the command a terminal, so that it prints as it does for a person.
    transcript = out / "wphx-check-error.ansi"
    result = subprocess.run(
        ["script", "--quiet", "--return", "--log-out", str(transcript), "--command", f"node '{cli}' check"],
        cwd=project,
        env={**os.environ, "TERM": "xterm-256color", "COLORTERM": "truecolor"},
        check=False,
    )
    # Without script(1)'s own first and last line, and with plain line ends: exactly what wphx printed.
    printed = transcript.read_bytes().split(b"\n", 1)[1].rsplit(b"\nScript done on", 1)[0]
    transcript.write_bytes(printed.replace(b"\r\n", b"\n"))
    (out / "wphx-check-error.exit-status.txt").write_text(f"{result.returncode}\n", encoding="utf-8")


def install(site: object, slug: str, archive: Path, bootstrap: str) -> None:
    site.copy(archive, f"/opt/wordpresshx/{slug}.zip")
    _, installed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{slug}.zip", "ziparchive", user="www-data", prints_html=True)
    first_vertical.require(installed["result"] is True, f"{slug}: {installed!r}")
    _, activated = site.php("/opt/wordpresshx/activate-plugin.php", f"{slug}/{slug}.php", bootstrap)
    first_vertical.require(activated["active"] is True and activated["error"] is None, f"{slug}: {activated!r}")


def main() -> None:
    cli = Path(sys.argv[1]).resolve()
    out = Path(sys.argv[2]).resolve()
    (out / "raw").mkdir(parents=True)
    failed: list[str] = []

    def attempt(name: str, action, *arguments) -> None:
        print(f"== {name}", flush=True)
        try:
            action(*arguments)
        except (Exception, SystemExit):
            traceback.print_exc()
            failed.append(name)

    with tempfile.TemporaryDirectory(prefix="readme-pictures-") as raw:
        scratch = Path(raw)
        attempt("error message", error_message, cli, scratch, out)
        for folder, _ in EXAMPLES.values():
            wphx(cli, ROOT / folder, "build")
        attempt("new theme", wphx, cli, scratch, "new", "theme", THEME)
        attempt("build theme", wphx, cli, scratch / THEME, "build")

        site = first_vertical.Site()
        try:
            first_vertical.prepare_site(site)
            for helper in ("scripts/pictures/seed.php", "scripts/scaffold/theme-wordpress.php"):
                site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
            seed = "/opt/wordpresshx/seed.php"
            slug = "recipe-cards"
            install(site, slug, ROOT / EXAMPLES[slug][0] / "dist" / f"{slug}.zip", EXAMPLES[slug][1])
            _, ids = site.php(seed, "content")
            container = site.run("ps", "--quiet", first_vertical.SERVICE).strip()

            def capture(stage: str) -> None:
                subprocess.run(
                    [
                        "docker", "run", "--rm", "--network", f"container:{container}", "--ipc=host",
                        "--mount", f"type=bind,src={ROOT / 'scripts/pictures'},dst=/work/pictures,readonly",
                        "--mount", f"type=bind,src={first_vertical.NODE_MODULES},dst=/work/node_modules,readonly",
                        "--mount", f"type=bind,src={out / 'raw'},dst=/work/raw",
                        "--mount", f"type=bind,src={ROBOTO},dst=/usr/share/fonts/truetype/roboto,readonly",
                        "--mount", f"type=bind,src={ROOT / 'scripts/pictures/fonts.conf'},dst=/etc/fonts/local.conf,readonly",
                        "-w", "/work/pictures", first_vertical.PLAYWRIGHT_IMAGE,
                        "node", "capture.mjs", stage, str(ids["post"]), str(ids["draft"]), "/work/raw",
                    ],
                    check=True,
                )

            attempt("settings page", capture, "settings")
            for layout in ("plain", "group"):
                attempt(f"content {layout}", site.php, seed, "layout", layout)
                attempt(f"card, {layout}", capture, f"card-{layout}")
            attempt("animation", capture, "animation")
            for slug in ("todo-readiness", "todo-lab"):
                attempt(f"install {slug}", install, site, slug, ROOT / EXAMPLES[slug][0] / "dist" / f"{slug}.zip", EXAMPLES[slug][1])
                attempt(slug, capture, slug)

            def use_theme() -> None:
                site.copy(scratch / THEME / "dist" / f"{THEME}.zip", f"/tmp/{THEME}.zip")
                theme = "/opt/wordpresshx/theme-wordpress.php"
                _, installed = site.php(theme, "install", f"/tmp/{THEME}.zip", "ziparchive", user="www-data")
                first_vertical.require(installed["result"] is True, repr(installed))
                _, activated = site.php(theme, "activate", THEME, user="www-data")
                first_vertical.require(activated["stylesheet"] == THEME, repr(activated))
                site.php(seed, "menu")
                capture("theme")

            attempt("theme", use_theme)
        finally:
            site.down()
    if failed:
        raise SystemExit("failed: " + ", ".join(failed))


if __name__ == "__main__":
    main()
