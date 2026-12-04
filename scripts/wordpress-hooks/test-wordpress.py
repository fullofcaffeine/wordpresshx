#!/usr/bin/env python3
"""Build a plugin on generated core hook contracts and run it in WordPress 7.0.

The wphx entry given as the first argument (packages/cli/build/wphx.js)
scaffolds the plugin typed-core and builds it with `wphx build`. Its Haxe
source registers one callback each on CoreHooks.theContent (a String
filter), CoreHooks.savePost (an action whose contract stops before the
WP_Post argument), CoreHooks.excerptLength (an Int filter),
CoreHooks.commentsOpen (a Bool filter with an Int argument) and
CoreHooks.theTitle (the reviewed the_title contract through its alias).

The test checks that the published plugin carries no CoreHooks class, then
installs the ZIP in a fresh WordPress 7.0 site through WordPress's upload
installer, activates it, and runs core-hooks-wordpress.php. That probe drives
WordPress's own code: wp_insert_post(), the_content(), wp_trim_excerpt(),
comments_open() and get_the_title(). Each expected value is written by hand
from the plugin source and WordPress 7.0 behavior, named next to it. No
_doing_it_wrong() report may appear: the generated adapter reports any call
whose arguments do not have the contract's types.
"""

from __future__ import annotations

import hashlib
import json
import sys
import tempfile
import time
import zipfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/scaffold"))
sys.path.insert(0, str(ROOT / "scripts/examples"))

plugin_production = import_module("test-plugin-production")
first_vertical = import_module("test-first-vertical")

SLUG = "typed-core"
PLUGIN = f"{SLUG}/{SLUG}.php"
BOOTSTRAP = "Typed\\Core\\Bootstrap"
BRIDGE = "Typed\\Core\\PrivateBridge"

SITE_SOURCE = """package typed.core;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\thooks: [
\t\t\tHook.filter(CoreHooks.theContent, Pages.addFooter),
\t\t\tHook.action(CoreHooks.savePost, Pages.rememberSave, Priority.Late),
\t\t\tHook.filter(CoreHooks.excerptLength, Pages.shorterExcerpt),
\t\t\tHook.filter(CoreHooks.commentsOpen, Pages.closeComments),
\t\t\tHook.filter(CoreHooks.theTitle, Pages.markTitle)
\t\t]
\t});
}
"""

PAGES_SOURCE = """package typed.core;

final class Pages {
\tstatic var lastSaved = 0;

\tpublic static function addFooter(content:String):String {
\t\treturn content + "<p>Last saved post: " + lastSaved + "</p>";
\t}

\tpublic static function rememberSave(postId:Int):Void {
\t\tlastSaved = postId;
\t}

\tpublic static function shorterExcerpt(length:Int):Int {
\t\treturn Std.int(length / 11);
\t}

\tpublic static function closeComments(open:Bool, postId:Int):Bool {
\t\treturn open && postId != lastSaved;
\t}

\tpublic static function markTitle(title:String, postId:Int):String {
\t\treturn title + " #" + postId;
\t}
}
"""

WORDS = "One two three four five six seven eight nine ten eleven twelve"


def expected_probe(first: int, second: int) -> dict[str, object]:
    return {
        # add_filter/add_action with accepted_args equal to the hook arguments
        # each callback takes; Priority.Late is 100.
        "registrations": {
            "the_content": {"priority": 10, "acceptedArgs": 1},
            "save_post": {"priority": 100, "acceptedArgs": 1},
            "excerpt_length": {"priority": 10, "acceptedArgs": 1},
            "comments_open": {"priority": 10, "acceptedArgs": 2},
            "the_title": {"priority": 10, "acceptedArgs": 2},
        },
        "first": first,
        "second": second,
        # the_content(): wpautop (priority 10, registered by core before the
        # plugin) wraps the text in <p>, then the callback appends the ID that
        # save_post last passed, the first post's, as wp_insert_post() fires it.
        "content": f"<p>{WORDS}</p>\n<p>Last saved post: {first}</p>",
        # wp_trim_excerpt(): excerpt_length passes the default 55, the callback
        # returns 55 / 11 = 5, and wp_trim_words() keeps five words and adds
        # the default excerpt_more, " [&hellip;]".
        "excerpt": "One two three four five [&hellip;]",
        # get_the_title(): the reviewed the_title passes the title and the post ID.
        "title": f"Core hooks #{first}",
        # comments_open(): both posts are open; the callback closes the one
        # whose ID save_post passed last, the second.
        "firstOpen": True,
        "secondOpen": False,
        "reports": [],
    }


def build(runtime: object, parent: Path) -> tuple[Path, dict[str, str]]:
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    source = project / "src/typed/core"
    (source / "Site.hx").write_text(SITE_SOURCE)
    (source / "Pages.hx").write_text(PAGES_SOURCE)
    documents = runtime.command(project, "build")
    assert any(value.get("event") == "build-published" for value in documents), documents
    package = project / "dist" / f"{SLUG}.zip"
    with zipfile.ZipFile(package) as archive:
        names = archive.namelist()
        files = {name.removeprefix(f"{SLUG}/"): hashlib.sha256(archive.read(name)).hexdigest() for name in names}
    # CoreHooks exists only at compile time: the macro reads a registration's
    # contract from it, and the private runtime's dead-code elimination drops it.
    assert not [name for name in names if "CoreHooks" in name], names
    runtime_classes = [name for name in names if name.endswith("/typed/core/Pages.php")]
    assert len(runtime_classes) == 1, names
    return package, files


def exercise(package: Path, files: dict[str, str]) -> dict[str, object]:
    site = first_vertical.Site()
    try:
        site.start()
        _, install = site.php("/opt/wordpresshx/install.php")
        assert install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, install
        for helper in (
            "scripts/scaffold/plugin-zip-wordpress.php",
            "compiler/wordpress/runtime/activate-plugin.php",
            "scripts/wordpress-hooks/core-hooks-wordpress.php",
        ):
            site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
        site.copy(package, f"/opt/wordpresshx/{SLUG}.zip")
        html, installed = site.php(
            "/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{SLUG}.zip", "ziparchive", user="www-data"
        )
        # Plugin_Upgrader::install_strings: the message after a successful upload.
        assert "<p>Plugin installed successfully.</p>" in html, html
        assert installed.get("result") is True and installed.get("files") == files, installed
        _, activation = site.php("/opt/wordpresshx/activate-plugin.php", PLUGIN, BOOTSTRAP)
        assert activation.get("active") is True and activation.get("booted") is True, activation
        assert activation.get("error") is None and activation.get("outputBytes") == 0, activation
        _, probe = site.php("/opt/wordpresshx/core-hooks-wordpress.php", BRIDGE)
        first, second = probe.get("first"), probe.get("second")
        assert isinstance(first, int) and isinstance(second, int) and first < second, probe
        assert probe == expected_probe(first, second), json.dumps(probe, indent=2)
        _, removed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
        assert removed.get("deleted") is True and removed.get("error") is None, removed
        return {"wordpress": "7.0", "hooks": sorted(probe["registrations"]), "doingItWrong": 0}
    finally:
        site.down()


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-wordpress.py <packages/cli/build/wphx.js>")
    cli = Path(sys.argv[1]).resolve()
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-core-hooks-") as raw:
        package, files = build(runtime, Path(raw))
        built = time.monotonic()
        result = exercise(package, files)
    print(
        json.dumps(
            {
                "check": "wordpresshx-core-hooks-wordpress-v1",
                **result,
                "seconds": {"build": round(built - started), "wordpress": round(time.monotonic() - built)},
                "outcome": "passed",
            },
            sort_keys=True,
        )
    )


if __name__ == "__main__":
    main()
