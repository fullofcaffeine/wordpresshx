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

wphx lets stock Haxe write source maps beside its PHP. So the test builds the plugin a second time with a `haxe` first on PATH
that leaves the option out. The plugin and its ZIP must have the same bytes.
"""

from __future__ import annotations

import json
import os
import re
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
		if (StringTools.startsWith(title, "shape:")) {
			return Shapes.run(title, id - 7); // shape
		}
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
    # Shapes for which reading Haxe's position comments, instead of its source maps, gave a wrong line, a failed build or a path
    # of the computer in the plugin.
    "src/trace/me/Shapes.hx": """package trace.me;

import wordpresshx.api.*;

final class Shapes {
	public static function run(name:String, zero:Int):String {
		return switch name {
			case "shape:else-if": elseIf(zero);
			case "shape:do-while": doWhile(zero);
			case "shape:closure": afterClosure(zero);
			case "shape:abstract": new Price(zero).text();
			case "shape:case-1": shared(Felt(Happy(2)), zero);
			case "shape:case-2": shared(Felt(Flat), zero);
			case "shape:case-3": shared(Text("a"), zero);
			case "shape:static": "" + Start.share;
			case _: unusual(name);
		}
	}

	/** Haxe writes the last case three times, once for each way that the nested pattern can fail. */
	static function shared(answer:Answer, zero:Int):String {
		return switch answer {
			case Felt(Happy(1)):
				"happy";
			case _:
				"" + 10 % zero; // case
		}
	}

	static function elseIf(zero:Int):String {
		if (zero == 5) {
			return "five";
		} else if (10 % zero == 0) { // else-if
			return "ten";
		}
		return "";
	}

	static function doWhile(zero:Int):String {
		var count = 0;
		do {
			count++;
		} while (10 % zero > count); // do-while
		return "" + count;
	}

	static function afterClosure(zero:Int):String {
		return "" + total([1, 2], item -> {
			final twice = item * 2;
			return twice;
		}, 10 % zero); // closure
	}

	static function total(list:Array<Int>, change:Int->Int, last:Int):Int {
		return list.map(change).length + last;
	}

	static function unusual(name:String):String {
		trace('On ${PostDate.gmt(name)}');
		return "two\nlines of " + Odd.place() + " # and a sign";
	}
}

enum Feeling {
	Happy(much:Int);
	Flat;
}

enum Answer {
	Felt(feeling:Feeling);
	Text(text:String);
}

/** Haxe gives the statements of an abstract's constructor a position without a length. */
abstract Price(Int) {
	public function new(cents:Int) {
		this = cents < 0 ? 0 : cents;
	}

	public function text():String {
		return "$" + (100 % this); // abstract
	}
}
""",
    # A build loads each class, so the value of the field must not fail there.
    "src/trace/me/Start.hx": """package trace.me;

final class Start {
	static final later = [1, 2].map(n -> {
		final next = n + 1;
		return next;
	});
	public static final share = 12 % (Sys.getEnv("TRACE_ME_FAILS") == null ? later.length : 0); // field

	static function __init__():Void {
		Sys.putEnv("TRACE_ME_STARTED", "1");
	}
}
""",
    "src/trace/me/Odd.hx": """package trace.me;

import haxe.macro.Context;
import haxe.macro.Expr;

/** Code of a macro that has no position. */
final class Odd {
	public static macro function place():Expr {
		final none = Context.makePosition({file: Context.getPosInfos(Context.currentPos()).file, min: -1, max: -1});
		final text = {pos: none, expr: ECall(macro Std.string, [macro Std.random(9)])};
		return {pos: none, expr: EBlock([{pos: none, expr: EVars([{name: "odd", expr: text}])}, macro odd])};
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


# Stock Haxe that writes no source maps for the PHP of the private runtime.
REFERENCE_HAXE = """#!/bin/sh
case " $* " in
  *" php-lib=runtime "*)
    for argument in "$@"; do
      shift
      [ "$argument" = source-map ] && argument=real-position
      set -- "$@" "$argument"
    done ;;
esac
exec "$REAL_HAXE" "$@"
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

    def run(
        self, *arguments: str, status: int = 0, folder: Path | None = None, text: str | None = None, limit: int = 600, more: dict[str, str] | None = None
    ) -> str:
        command = ["node", str(self.entry), *arguments]
        result = subprocess.run(command, cwd=folder or self.root, env=os.environ | (more or {}), input=text, text=True, capture_output=True, timeout=limit)
        assert result.returncode == status, f"wphx {' '.join(arguments)} exited {result.returncode}, not {status}:\n{result.stdout}{result.stderr}"
        return result.stdout + result.stderr

    def error(self, hook: str, text: str, *options: str, more: dict[str, str] | None = None) -> str:
        """What PHP logs when WordPress runs this filter."""
        log = self.site / "debug.log"
        log.unlink(missing_ok=True)
        command = ["php", "-d", "display_errors=0", "-d", "log_errors=1", "-d", f"error_log={log}", *options, "site.php", hook, text]
        result = subprocess.run(command, cwd=self.site, env=os.environ | (more or {}), text=True, capture_output=True, timeout=60)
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
    assert under(output, "Uncaught") == under(output, " on line ") == ["=> the Haxe class haxe.Exception, which has no known line for this place"], output
    assert under(output, "/includes/") == ["=> PHP that wphx adds"], output
    assert "PHP names no version of a file" in output, output

    # An error of PHP itself, with the call that led to it.
    output = project.run("trace", "-", text=project.error("the_title", "One"))
    assert "Modulo by zero" in output and f"First place in your code: {place('divided')}\n" in output, output
    assert under(output, "Uncaught") == under(output, " on line ") == [f"=> {place('divided')}"], output
    assert f"=> {place('shared')}" in under(output, "Labels::share("), output

    # PHP writes tags around the file and the line for a browser. Where PHP has Xdebug, as in CI, that writes a table instead.
    for mode, tag in (("off", "b"), ("develop", "[bi]")):
        html = project.error("the_title", "One", "-d", "log_errors=0", "-d", "display_errors=1", "-d", "html_errors=1", more={"XDEBUG_MODE": mode})
        assert re.search(f" on line <{tag}>", html), html
        output = project.run("trace", "-", text=html)
        assert f"=> {place('divided')}" in under(output, " on line <"), output

    # The markup package, which another compiler makes. The error is of a function that WordPress calls while it escapes the text.
    output = project.run("trace", "-", text=project.error("comment_text", "refused"))
    assert f"=> {place('markup')}" in under(output, "): esc_html("), output
    assert f"First place in your code: {place('markup')}\n" in output, output

    # Haxe writes the body of WordPressHx's `tr` in place of this call. The place is the statement around it.
    output = project.run("trace", "-", text=project.error("enter_title_here", "Title"))
    assert under(output, "Labels.php(") == [f"=> {place('near')}"], output

    for shape in ("else-if", "do-while", "closure", "abstract", "case-1", "case-2", "case-3"):
        output = project.run("trace", "-", text=project.error("the_title", f"shape:{shape}"))
        exact = place("case" if shape.startswith("case-") else shape)
        assert "Modulo by zero" in output and f"First place in your code: {exact}\n" in output, output
        assert f"=> {place('shape')}" in under(output, "Shapes::run("), output
    # A class with `__init__` starts with the first class of the plugin, so this error is before the call of the callback.
    output = project.run("trace", "-", text=project.error("the_title", "One", more={"TRACE_ME_FAILS": "1"}))
    assert under(output, "Uncaught") == [f"=> {place('field')}"], output
    # The line that starts the class is Haxe's own.
    assert under(output, "Start::__hx__init()") == ["=> the Haxe class trace.me.Start, which has no known line for this place"], output


def check_bytes(project: Project, folder: Path) -> None:
    """The plugin is the one that stock Haxe writes without source maps."""
    tools = folder / "tools"
    tools.mkdir()
    (tools / "haxe").write_text(REFERENCE_HAXE)
    (tools / "haxe").chmod(0o755)
    haxe = shutil.which("haxe")
    assert haxe is not None, "the test needs haxe on PATH"
    reference = folder / "reference" / SLUG
    shutil.copytree(project.root, reference, ignore=shutil.ignore_patterns("build", "dist"), symlinks=True)
    project.run("build", folder=reference, more={"PATH": f"{tools}{os.pathsep}{os.environ['PATH']}", "REAL_HAXE": haxe})
    maps = [path.name for path in (reference / "dist").rglob("*.php.map")]
    assert maps == ["5_Badge.php.map"], f"the reference build had source maps of stock Haxe: {maps}"

    def shipped(root: Path) -> dict[str, bytes]:
        plugin = root / "build/wordpress" / SLUG
        files = {path.relative_to(plugin).as_posix(): path.read_bytes() for path in plugin.rglob("*") if path.is_file()}
        return files | {"the ZIP": (root / "dist" / f"{SLUG}.zip").read_bytes()}

    ours, theirs = shipped(project.root), shipped(reference)
    different = sorted(name for name in ours.keys() | theirs.keys() if ours.get(name) != theirs.get(name))
    assert not different, f"these files are not what stock Haxe writes without source maps: {different}"


def check_forms(project: Project) -> None:
    """Other texts with a place, and files that wphx must not call its own."""
    error = project.error("the_title", "One")
    file, line = re.search(r"in (\S.*/Labels\.php):(\d+)", error).groups()
    for text in (
        # recovery_mode_email of WordPress, wp-includes/class-wp-recovery-mode-email-service.php.
        f"An error of type E_ERROR was caused in line {line} of the file {file}. Error message: Allowed memory size of 9 bytes exhausted",
        f"An error of type E_ERROR was caused in line {line} of the file C:\\{file[1:].replace('/', chr(92))}. Error message: Allowed memory size",
        f"<b>Fatal error</b>: Allowed memory size exhausted in {file} on line <i>{line}</i>",
        # A row of Xdebug's table.
        f"<td title='{file}' bgcolor='#eeeeec'>.../Labels.php<b>:</b>{line}</td>\n{file}<b>:</b>{line}",
        f"PHP Warning:  Undefined variable $a in {file} on line {line}",
    ):
        assert f"First place in your code: {place('divided')}\n" in project.run("trace", "-", text=text), text
    badge = next(path for path in (project.root / "build/wordpress" / SLUG).rglob("5_Badge.php")).relative_to(project.root / "build/wordpress" / SLUG)
    for other in (
        "/srv/wp-content/plugins/other/other.php:12",
        # The site's folder has the plugin's name.
        f"/var/www/{SLUG}/wp-includes/class-wp-hook.php:324",
        f"/var/www/{SLUG}/wp-content/plugins/other/includes/other.php:12",
        # PHP that an author wrote, in the plugin's folder.
        f"/srv/wp-content/plugins/{SLUG}/templates/mine.php:5",
        # A theme with the plugin's name, and one with an author's own PHP.
        f"/srv/wp-content/themes/{SLUG}/{badge}:10",
        f"/srv/wp-content/themes/{SLUG}/includes/mine.php:10",
    ):
        output = project.run("trace", "-", text=f"PHP Fatal error:  Uncaught Error: no in {other}\n")
        assert f"No line of this error comes from the Haxe of {SLUG}.\n" in output and "=>" not in output, output
    # A theme whose markup package has the same name, or this plugin in a folder with another name.
    output = project.run("trace", "-", text=f"PHP Fatal error:  Uncaught Error: no in /srv/wp-content/plugins/{SLUG}-1/{badge}:10\n")
    assert f"The folder {SLUG}-1 has a file with the path of one of {SLUG}." in output and "=>" not in output, output
    assert "it names no place in a script and no line of a PHP file" in project.run("trace", "-", text="Error: no\n")


def check_theme(project: Project, folder: Path) -> None:
    """The markup package of a theme: the footer of the theme that `wphx new theme` writes, with the same error as in the plugin."""
    project.run("new", "theme", "trace-theme", folder=folder)
    theme = folder / "trace-theme"
    project.run("build", folder=theme)
    built = theme / "build/wordpress/trace-theme"
    footer = next(built.rglob("*_SiteFooter.php"))
    namespace, name = (re.search(pattern, footer.read_text(), re.M)[1] for pattern in (r"^namespace (.+);", r"class (\w+)"))
    themes = project.site / "wp-content/themes"
    shutil.copytree(built, themes / "trace-theme")
    call = f"function esc_html( $text ) {{ throw new Error( 'refused' ); }} require '{themes / footer.relative_to(built.parent)}'; {namespace}\\{name}::render( array( 'name' => 'a' ) );"
    result = subprocess.run(["php", "-d", "display_errors=1", "-d", "log_errors=0", "-d", "html_errors=0", "-r", call], text=True, capture_output=True, timeout=60)
    source = "src/trace/theme/markup/SiteFooter.hx"
    line = 1 + next(number for number, text in enumerate((theme / source).read_text().split("\n")) if "return <" in text)
    output = project.run("trace", "-", folder=theme, text=result.stdout)
    assert f"First place in your code: {source}:{line}\n" in output, result.stdout + output


def check_other(project: Project, folder: Path) -> None:
    windows = "PHP Fatal error:  Uncaught Error: no in C:\\wp\\wp-content\\plugins\\trace-me\\includes\\Bootstrap.php:12\n"
    assert "=> PHP that wphx adds" in project.run("trace", "-", text=windows)
    # A log with a very long word, such as encoded data; a search that starts at each of its characters does not end in a minute.
    assert f"First place in your code: {place('thrown')}\n" in project.run("trace", "-", text="x" * 1000000 + "\n" + project.error("the_title", "Two words"), limit=60)
    assert "First place" not in project.run("trace", "-", text="https://example.org/a.js," * 40000 + "\n", limit=60)

    maps = project.root / "dist" / f"{SLUG}-source-maps"
    error = project.error("the_title", "Two words")
    # The site of `wphx dev` runs a copy, whose path does not name the plugin (PluginGenerations.CONTAINER_ROOT).
    copy = error.replace(f"{project.site}/wp-content/plugins/{SLUG}/", "/opt/wordpresshx/plugin/g-0123456789abcdef/")
    output = project.run("trace", "-", text=copy)
    assert copy != error and f"First place in your code: {place('thrown')}\n" in output, output
    assert under(output, "/includes/") == ["=> PHP that wphx adds"], output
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
    # The maps of a release, which its author keeps beside the ZIP, are not those of the last build.
    shutil.copytree(maps, maps.with_name(f"{SLUG}-0.1.0-source-maps"))
    project.run("build")
    moved = place("thrown").rsplit(":", 1)
    output = project.run("trace", "-", text=error)
    assert f"{moved[0]}:{int(moved[1]) + 1}\n" in output and "has changed" not in output, output


def main() -> None:
    entry = Path(sys.argv[1] if len(sys.argv) > 1 else PACKAGE / "build/wphx.js").resolve()
    with tempfile.TemporaryDirectory(prefix="wphx-php-trace-") as name:
        folder = Path(name).resolve()
        project = Project(entry, folder)
        check_bytes(project, folder)
        check_errors(project)
        check_forms(project)
        check_theme(project, folder)
        check_other(project, folder)
    print("PHP trace checks passed: errors of hook callbacks and of markup packages lead to their Haxe lines, and the PHP is stock Haxe's")


if __name__ == "__main__":
    main()
