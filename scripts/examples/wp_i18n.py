"""WP-CLI's i18n commands for the example checks, run as WordPress.org's tools would run them.

The first-vertical check (test-first-vertical.py) and the editor-examples check
(test-editor-examples.py) both extract a built plugin's messages with
`wp i18n make-pot`, give a hand-written translation the built plugin's
references with `wp i18n update-po`, and compile it with `wp i18n make-mo`
(for PHP) and `wp i18n make-json` (one file for each editor script). Every
command runs in the pinned WP-CLI image (docker/images.lock.json,
wpCli212Php84) without network, as the user that runs the check.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WP_CLI_IMAGE = json.loads((ROOT / "docker/images.lock.json").read_text())["images"]["wpCli212Php84"]["reference"]

# A German core translation without messages: WordPress lets a site use a
# language only when WP_LANG_DIR holds its core translation (sanitize_option
# of WPLANG checks get_available_languages()).
GERMAN_CORE_PO = (
    'msgid ""\nmsgstr ""\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Language: de_DE\\n"\n'
    '"Plural-Forms: nplurals=2; plural=(n != 1);\\n"\n'
)

Message = tuple[str | None, str, str | None]


def wp_cli(work: Path, *arguments: str) -> subprocess.CompletedProcess[str]:
    """Run `wp <arguments>` with `work` mounted at /work; a failure stops the check.

    The container runs as this process's user, so the files it writes belong
    to that user and the next step can read and replace them: on Linux, files
    a container writes as another user (the image's www-data) cannot be
    changed by the host user afterwards. HOME points at /tmp, because that
    user has no home directory in the image.
    """
    # An implicit pull can fail before WP-CLI starts. Keep cached images
    # usable offline and give only a missing image the normal fetch policy.
    image = subprocess.run(["docker", "image", "inspect", WP_CLI_IMAGE], capture_output=True, check=False)
    if image.returncode != 0:
        subprocess.run(["bash", str(ROOT / "scripts/ci/fetch.sh"), "docker", "pull", WP_CLI_IMAGE], check=True, stdout=sys.stderr)

    result = subprocess.run(
        ["docker", "run", "--rm", "--pull=never", "--network", "none", "--user", f"{os.getuid()}:{os.getgid()}", "-e", "HOME=/tmp",
         "-v", f"{work}:/work", WP_CLI_IMAGE, "wp", *arguments],
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0:
        raise SystemExit(f"wp {' '.join(arguments)} failed:\n{result.stdout}{result.stderr}")
    return result


def pot_entries(text: str) -> dict[Message, list[str]]:
    """The messages of a POT file that code names, with their translator comments, leaving out the plugin header's."""
    entries: dict[Message, list[str]] = {}
    for block in text.split("\n\n"):
        fields: dict[str, list[str]] = {}
        references: list[str] = []
        comments: list[str] = []
        current = None
        for line in block.splitlines():
            if line.startswith("#: "):
                references += line[3:].split()
                continue
            if line.startswith("#. "):
                comments.append(line[3:])
                continue
            if line.startswith("#"):
                continue
            match = re.match(r'^(msgctxt|msgid_plural|msgid|msgstr(?:\[\d+\])?) (".*")$', line)
            if match:
                current = match.group(1)
                fields[current] = [match.group(2)]
            elif line.startswith('"') and current:
                fields[current].append(line)
        text_of = lambda name: "".join(json.loads(part) for part in fields[name]) if name in fields else None
        msgid = text_of("msgid")
        code_references = [reference for reference in references if ":" in reference and not reference.startswith("blocks/")]
        if msgid and code_references:
            entries[(text_of("msgctxt"), msgid, text_of("msgid_plural"))] = comments
    return entries


def make_pot(work: Path, slug: str) -> tuple[dict[Message, list[str]], str, Path]:
    """`wp i18n make-pot` on the plugin folder `work/<slug>`: its messages, its warnings, and the POT file."""
    # block.json's title and description are the plugin's own strings (its textdomain is the slug), but make-pot
    # needs the network to fetch block-i18n.json for them, and these checks run without one (wordpresshx-khj.1.67).
    result = wp_cli(work, "i18n", "make-pot", f"/work/{slug}", f"/work/{slug}.pot", f"--domain={slug}", "--skip-block-json", "--skip-theme-json")
    pot = work / f"{slug}.pot"
    return pot_entries(pot.read_text()), result.stderr, pot


def translate(work: Path, pot: Path, po_source: Path, slug: str, locale: str = "de_DE") -> dict[str, object]:
    """A hand-written translation, given the references of `pot` with update-po, compiled with make-mo and make-json."""
    po = work / f"{slug}-{locale}.po"
    po.write_bytes(po_source.read_bytes())
    wp_cli(work, "i18n", "update-po", f"/work/{pot.name}", f"/work/{po.name}")
    output = work / "compiled"
    output.mkdir()
    wp_cli(work, "i18n", "make-mo", f"/work/{po.name}", "/work/compiled")
    wp_cli(work, "i18n", "make-json", f"/work/{po.name}", "/work/compiled", "--no-purge")
    return {"mo": output / f"{slug}-{locale}.mo", "json": sorted(output.glob(f"{slug}-{locale}-*.json"))}


def core_mo(work: Path) -> Path:
    """The empty German core translation, compiled with make-mo."""
    core = work / "core"
    core.mkdir(parents=True)
    (core / "de_DE.po").write_text(GERMAN_CORE_PO)
    wp_cli(core, "i18n", "make-mo", "/work/de_DE.po", "/work")
    return core / "de_DE.mo"
