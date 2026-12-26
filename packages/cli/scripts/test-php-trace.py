#!/usr/bin/env python3
"""Make real PHP errors in a built plugin, and check that `wphx trace` names their Haxe lines.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-php-trace.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. It needs PHP 8 on the host. CI runs this script in the
`haxe (cli)` job.

PHP writes each error itself, into the file that `error_log` names, as it does for WordPress's debug.log. SITE_PHP stands in
for the few WordPress functions that the plugin calls. The expected lines come from the comments in the Haxe files below
(`// thrown`), not from the maps. The plugin's folder is below one with a space in its name, as some local WordPress tools
make it.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parent.parent
SLUG = "trace-me"
FILES = {
    "src/trace/me/Site.hx": """package trace.me;

import trace.me.markup.Badge;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class Site {
	public static final definition = WordPress.plugin({
		description: "Fails on purpose.",
		hooks: [
			Hook.filter(Hooks.theTitle, Labels.title),
			Hook.filter(CoreHooks.enterTitleHere, Labels.hint),
			Hook.filter(CoreHooks.commentText, Badge.render)
		]
	});
}
""",
    "src/trace/me/Labels.hx": """package trace.me;

import wordpresshx.api.*;
import wordpresshx.I18n.*;

final class Labels {
	public static function title(title:String, id:Int):String {
		final words = title.split(" ");
		if (words.length > 1) {
			throw 'no label for $title'; // thrown
		}
		final parts = share(id, words.length - 1); // shared
		return title + parts;
	}

	static function share(total:Int, parts:Int):Int {
		var rest = total;
		while (rest > 100) {
			rest -= 100;
		}
		return rest % parts; // divided
	}

	public static function hint(text:String, post:HookPost):String {
		return text == "" ? text : tr("A short title"); // near
	}
}
""",
    "src/trace/me/markup/Badge.hx": """package trace.me.markup;

final class Badge {
	public static function render(text:String):ServerMarkup {
		final label = tr("Badge");
		return <p class="badge">{label}: {text}</p>; // markup
	}
}
""",
}
SITE_PHP = """<?php
define( 'ABSPATH', __DIR__ . '/' );
class WP_Post { public $ID = 7; public $post_type = 'post'; }
$filters = array();
function add_filter( $name, $callback, $priority = 10, $count = 1 ) { global $filters; $filters[ $name ] = $callback; }
function add_action( $name, $callback, $priority = 10, $count = 1 ) {}
function get_option( $name, $default = false ) { return 'blog_charset' === $name ? 'UTF-8' : $default; }
function is_utf8_charset( $charset ) { return 'UTF-8' === $charset; }
function esc_html( $text ) { if ( 'refused' === $text ) { throw new Error( 'a filter of another plugin failed' ); } return htmlspecialchars( $text ); }
function esc_attr( $text ) { return htmlspecialchars( $text ); }
function __( $text, $domain ) { if ( 'A short title' === $text ) { throw new Error( 'no translation' ); } return $text; }
require __DIR__ . '/wp-content/plugins/trace-me/trace-me.php';
$arguments = array( 'the_title' => array( $argv[2], 7 ), 'enter_title_here' => array( $argv[2], new WP_Post() ), 'comment_text' => array( $argv[2] ) );
echo $filters[ $argv[1] ]( ...$arguments[ $argv[1] ] );
"""


class Project:
    def __init__(self, entry: Path, folder: Path) -> None:
        self.entry = entry
        self.root = folder / SLUG
        self.site = folder / "Local Sites" / "shop"
        self.run("new", "plugin", SLUG, folder=folder)
        for name, text in FILES.items():
            (self.root / name).parent.mkdir(parents=True, exist_ok=True)
            (self.root / name).write_text(text)
        self.run("build")
        plugins = self.site / "wp-content/plugins"
        shutil.copytree(self.root / "build/wordpress" / SLUG, plugins / SLUG)
        (self.site / "site.php").write_text(SITE_PHP)

    def run(self, *arguments: str, status: int = 0, folder: Path | None = None, text: str | None = None, limit: int = 600) -> str:
        command = ["node", str(self.entry), *arguments]
        result = subprocess.run(command, cwd=folder or self.root, input=text, text=True, capture_output=True, timeout=limit)
        assert result.returncode == status, f"wphx {' '.join(arguments)} exited {result.returncode}, not {status}:\n{result.stdout}{result.stderr}"
        return result.stdout + result.stderr

    def error(self, hook: str, text: str, *options: str) -> str:
        """What PHP logs when WordPress runs this filter."""
        log = self.site / "debug.log"
        log.unlink(missing_ok=True)
        command = ["php", "-d", "display_errors=0", "-d", "log_errors=1", "-d", f"error_log={log}", *options, "site.php", hook, text]
        result = subprocess.run(command, cwd=self.site, text=True, capture_output=True, timeout=60)
        assert result.returncode == 255, f"PHP exited {result.returncode}:\n{result.stdout}{result.stderr}"
        return (log.read_text() if log.exists() else "") + result.stdout


def place(mark: str) -> str:
    """The file and line that end with this comment."""
    found = [f"{name}:{number}" for name, text in FILES.items() for number, line in enumerate(text.split("\n"), 1) if line.endswith(f"// {mark}")]
    assert len(found) == 1, (mark, found)
    return found[0]


def under(output: str, needle: str) -> list[str]:
    """The places that wphx wrote under each line with this text."""
    lines = output.split("\n")
    return [below.strip() for line, below in zip(lines, lines[1:]) if needle in line and below.strip().startswith("=> ")]


def check_errors(project: Project) -> None:
    thrown = project.error("the_title", "Two words")
    output = project.run("trace", "-", text=thrown)
    assert thrown.rstrip() in "\n".join(line for line in output.split("\n") if not line.strip().startswith("=> ")), output
    assert f"First place in your code: {place('thrown')}\n" in output, output
    # Haxe makes the exception of a `throw 'text'` in its own Exception.php, so PHP names that file first.
    assert f"=> {place('thrown')}" in under(output, "Exception::thrown("), output
    for added in ("Uncaught", " on line ", "/includes/"):
        assert under(output, added) == ["=> PHP that wphx or Haxe adds, with no line in your code"], output
    assert "PHP names no version of a file" in output, output

    # An error of PHP itself, with the call that led to it.
    output = project.run("trace", "-", text=project.error("the_title", "One"))
    assert "Modulo by zero" in output and f"First place in your code: {place('divided')}\n" in output, output
    assert under(output, "Uncaught") == under(output, " on line ") == [f"=> {place('divided')}"], output
    assert f"=> {place('shared')}" in under(output, "Labels::share("), output

    # PHP writes tags around the file and the line for a browser.
    html = project.error("the_title", "One", "-d", "log_errors=0", "-d", "display_errors=1", "-d", "html_errors=1")
    assert "</b> on line <b>" in html, html
    assert f"=> {place('divided')}" in under(project.run("trace", "-", text=html), "on line <b>")

    # The markup package, which another compiler makes. The error is of a function that WordPress calls while it escapes the text.
    output = project.run("trace", "-", text=project.error("comment_text", "refused"))
    assert f"=> {place('markup')}" in under(output, "): esc_html("), output
    assert f"First place in your code: {place('markup')}\n" in output, output

    # In `condition ? tr("...") : text`, Haxe gives the call the line of WordPressHx's `tr`. The last own line before it is the call's.
    output = project.run("trace", "-", text=project.error("enter_title_here", "Title"))
    near = under(output, "Labels.php(")
    assert len(near) == 1 and near[0].startswith("=> wordpresshx/I18n.hx:"), output
    assert near[0].endswith(f" (WordPressHx or Haxe), called near {place('near')}"), output
    assert f"First place in your code: near {place('near')}\n" in output, output


def check_other(project: Project, folder: Path) -> None:
    other = project.run("trace", "-", text="PHP Fatal error:  Uncaught Error: no in /srv/wp-content/plugins/other/other.php:12\n")
    assert "No line of this error is in trace-me.\n" in other, other
    windows = "PHP Fatal error:  Uncaught Error: no in C:\\wp\\wp-content\\plugins\\trace-me\\includes\\Bootstrap.php:12\n"
    assert "=> PHP that wphx or Haxe adds" in project.run("trace", "-", text=windows)
    # A log with a very long word, such as encoded data; a search that starts at each of its characters does not end in a minute.
    assert f"First place in your code: {place('thrown')}\n" in project.run("trace", "-", text="x" * 1000000 + "\n" + project.error("the_title", "Two words"), limit=60)

    maps = project.root / "dist" / f"{SLUG}-source-maps"
    error = project.error("the_title", "Two words")
    # The site of `wphx dev` runs a copy, whose path does not name the plugin (PluginGenerations.CONTAINER_ROOT).
    copy = error.replace(f"{project.site}/wp-content/plugins/{SLUG}/", "/opt/wordpresshx/plugin/g-0123456789abcdef/")
    output = project.run("trace", "-", text=copy)
    assert copy != error and f"First place in your code: {place('thrown')}\n" in output, output
    assert under(output, "/includes/") == ["=> PHP that wphx or Haxe adds, with no line in your code"], output
    assert place("thrown") in project.run("trace", "-", "--maps", str(maps), folder=folder, text=error)
    for path in maps.rglob("*.map"):
        content = path.read_text()
        assert str(folder) not in content and str(Path.home()) not in content, f"a path of this computer is in {path.name}"
        assert all(source.startswith((f"wphx://{SLUG}/src/", "wphx://_sdk/")) for source in json.loads(content)["sources"]), content
    plugin = project.root / "build/wordpress" / SLUG
    assert not list(plugin.rglob("*.map")), "a map is in the plugin"
    for path in plugin.rglob("*.php"):
        assert ".hx:" not in path.read_text(), f"a Haxe position is in {path.relative_to(plugin)}"
    assert not [name for name in subprocess.run(["unzip", "-Z1", f"dist/{SLUG}.zip"], cwd=project.root, text=True, capture_output=True, check=True).stdout.split() if name.endswith(".map")]

    labels = project.root / "src/trace/me/Labels.hx"
    labels.write_text("// A new first line.\n" + labels.read_text())
    output = project.run("trace", "-", text=error)
    assert "src/trace/me/Labels.hx has changed since the last build" in output, output
    project.run("build")
    moved = place("thrown").rsplit(":", 1)
    output = project.run("trace", "-", text=error)
    assert f"{moved[0]}:{int(moved[1]) + 1}\n" in output and "has changed" not in output, output


def main() -> None:
    entry = Path(sys.argv[1] if len(sys.argv) > 1 else PACKAGE / "build/wphx.js").resolve()
    with tempfile.TemporaryDirectory(prefix="wphx-php-trace-") as name:
        folder = Path(name).resolve()
        project = Project(entry, folder)
        check_errors(project)
        check_other(project, folder)
    print("PHP trace checks passed: errors of hook callbacks and of the markup package lead to their Haxe lines")


if __name__ == "__main__":
    main()
