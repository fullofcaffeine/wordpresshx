package haxereport;

import wordpresshx.cli.HaxeReport;
import wordpresshx.cli.PathText;
import wordpresshx.cli.SourcePosition;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	Prints what HaxeReport reads from hand-written Haxe 4.3 output, with the
	code, problem and fix of an error that has a code, for
	packages/cli/scripts/test-diagnostic-positions.py to compare with
	test/haxe-report/expected/reports.txt. The locator stands in for
	MachinePaths.locate: the project is /project, its state root .wphx, a build
	stage /stage (named `<wphx-api>` in machine output); any other absolute
	file is external, named by its file name; a relative file is a project
	file.

	Then it prints how PathText rewrites the absolute paths in hand-written
	messages. The namer stands in for MachinePaths: the project is /project,
	a build stage /stage (`<wphx-api>`), a home folder with a space in its
	name /work/John Smith (a home folder, as the namer sees it), whose
	haxe/std directory is Haxe's standard
	library (`<haxe-std>`), and `~/` is that home folder; any other file
	below /opt, on a drive or on a UNC share is named by its file name, and
	any other path, such as a REST route, gets no name.
**/
final class PrintReports {
	static final CASES:Array<{name:String, output:String}> = [
		{
			name: "a type error with a note, then a second error",
			output: "src/a/Main.hx:7: characters 8-10 : Int should be String\n" + "src/a/Main.hx:7: characters 8-10 : ... For function argument 'x'\n" +
			"src/a/Main.hx:8: characters 3-22 : Int should be String\n"
		},
		{name: "notes at other places keep their positions",
			output: "src/a/Child.hx:6: characters 27-28 : Field f overrides parent class with different or incomplete type\n"
			+ "src/a/Base.hx:2: characters 18-19 : ... Base field is defined here\n"
			+ "src/a/Child.hx:6: characters 27-28 : ... error: String should be Int\n"
			+ "/stage/source/wordpresshx/WordPress.hx:120: characters 5-9 : SDK check failed\n"
			+ "/project/src/a/Site.hx:4: characters 3-30 : ... Called from here\n"},
		{name: "a macro error of two lines, and a warning of two lines that is not an error",
			output: "/project/src/a/Site.hx:3: characters 1-6 : Warning : (WDeprecated) old\n"
			+ "/project/src/a/Site.hx:3: characters 1-6 : ... old, continued\n"
			+ "/project/src/a/Site.hx:9: characters 3-16 : first line\n"
			+ "/project/src/a/Site.hx:9: characters 3-16 : ... second line\n"},
		{
			name: "a positionless warning of two lines before an error",
			output: "(unknown) : Warning : init first\n" + "(unknown) : ... init second\n" + "src/a/Err.hx:3: characters 3-21 : String should be Int\n"
		},
		{
			name: "a range over several lines",
			output: "/project/src/fixture/markup/InlineViews.hx:13: lines 13-15 : The dynamic block renders with an inline function\n"
		},
		{name: "positionless errors, and message text that looks like a position",
			output: "Type not found : a.Nope\n"
			+ "(unknown) : src/Fake.hx:3: characters 1-2 : injected\n"
			+ "(unknown) : ... a note of it\n"
			+ "Note : src/Other.hx:4: characters 1-2 : not a position either\n"},
		{
			name: "an uncaught exception on the interpreter",
			output: "test/unit/BootTest.hx:4: characters 3-8 : Uncaught exception boom\n"
		},
		{name: "codes in the message, a generated file, a stage and a library",
			output: "/project/src/a/editor/Card.hx:4: characters 10-20 : WPX3207: Slider is not in a component catalog\n"
			+ "/project/.wphx/bootstrap/project.hxml:2: characters 1-5 : WPHX2000 unknown flag\n"
			+ "/stage/source/wordpresshx/WordPress.hx:120: characters 5-9 : generated\n"
			+ "/opt/haxe/haxe_libraries/tink_core/src/tink/core/Future.hx:30: characters 2-12 : external\n"},
		{name: "the code and the fix of a WordPressHx compile-time check, and messages that only look like one",
			output: "/project/src/a/Site.hx:6: characters 3-40 : WPHX7009: WordPress.plugin updateUri `http://a` is not an https URI. Fix: Use an https URI. Fix: or none.\n"
			+ "/project/src/a/Site.hx:7: characters 3-10 : WPHX7031: A check without a fix.\n"
			+ "/project/src/a/Site.hx:8: characters 3-10 : WPHX70310: five digits. Fix: no code.\n"
			+ "/project/src/a/Site.hx:9: characters 3-10 : Error WPHX7001: not at the start. Fix: no code.\n"},
		{
			name: "a Windows drive letter in the path",
			output: "C:\\work\\src\\a\\Main.hx:5: characters 2-4 : Unknown identifier : x\n"
		}
	];

	static final TEXT_ROOTS = ["/project", "/stage", "/work/John Smith"];

	static final TEXTS:Array<{name:String, text:String}> = [
		{name: "a project file in Haxe's report", text: "/project/src/a/Main.hx:7: characters 8-10 : Int should be String"},
		{name: "a home folder with a space in its name", text: "/work/John Smith/haxe/std/StdTypes.hx:12: characters 1-5 : ... Base field is defined here"},
		{name: "a path that ends a sentence", text: "macro failed reading /stage/source/wordpresshx/WordPress.hx."},
		{name: "paths in quotes, brackets and after =", text: "open '/opt/tool/bin/php' (/project/build/x.php) --cwd=/project/src"},
		{name: "the project root itself", text: "the project /project has no plugin"},
		{name: "a drive and a UNC share", text: "C:\\work\\src\\Main.hx:5: x and \\\\srv\\share\\StdTypes.hx"},
		{
			name: "a haxelib version directory with commas, and paths in a list",
			text: "/opt/haxelib/foo/1,2,3/src/Foo.hx:3: x, then /opt/b/c.hx, /opt/d/e.hx,/opt/f/g.hx"
		},
		{name: "paths after a colon", text: "PATH=/opt/a/bin:/opt/b/bin"},
		{name: "a file URL", text: "at file:///project/src/a/Main.hx:1:2"},
		{name: "a path from the home folder", text: "npm log in ~/haxe/std/StdTypes.hx"},
		{
			name: "text that holds no path of this machine",
			text: "http://127.0.0.1:8888/wp-admin/, src/a/B.hx, <haxe-std>/StdTypes.hx, a/b, /wp-json/acme/v1 and /projectx/src/A.hx"
		}
	];

	/** The name MachinePaths would give `path`, or null for a path that names no file of this machine. */
	static function name(found:String):Null<String> {
		final path = StringTools.startsWith(found, "~/") ? "/work/John Smith" + found.substr(1) : found;
		if (path == "/project") {
			return ".";
		}
		if (StringTools.startsWith(path, "/project/")) {
			return path.substr("/project/".length);
		}
		if (StringTools.startsWith(path, "/stage/")) {
			return "<wphx-api>/" + path.substr("/stage/".length);
		}
		if (StringTools.startsWith(path, "/work/John Smith/haxe/std/")) {
			return "<haxe-std>/" + path.substr("/work/John Smith/haxe/std/".length);
		}
		if (StringTools.startsWith(path, "/opt/") || path.indexOf(":\\") == 1 || StringTools.startsWith(path, "\\\\")) {
			return "<external>/" + path.split("\\").join("/").split("/").pop();
		}
		return null;
	}

	static function locate(file:String):HaxeLocation {
		if (StringTools.startsWith(file, "/project/.wphx/")) {
			final path = file.substr("/project/".length);
			return {path: path, display: path, origin: SourceOrigin.Generated};
		}
		if (StringTools.startsWith(file, "/project/")) {
			final path = file.substr("/project/".length);
			return {path: path, display: path, origin: SourceOrigin.Project};
		}
		if (StringTools.startsWith(file, "/stage/source/")) {
			return {path: "<wphx-api>/" + file.substr("/stage/source/".length), display: file, origin: SourceOrigin.Generated};
		}
		if (StringTools.startsWith(file, "/") || file.indexOf(":\\") == 1) {
			final name = file.split("\\").join("/").split("/").pop();
			return {path: "<external>/" + name, display: file, origin: SourceOrigin.External};
		}
		return {path: file, display: file, origin: SourceOrigin.Project};
	}

	static function describe(position:Null<SourcePosition>):String {
		return position == null ? "positionless" : [
			position.origin,
			position.path,
			"display=" + position.display,
			"line=" + position.line,
			"column=" + position.column,
			"endLine=" + position.endLine,
			"endColumn=" + position.endColumn
		].join(" ");
	}

	static function main():Void {
		final lines:Array<String> = [];
		for (item in CASES) {
			lines.push("# " + item.name);
			for (error in HaxeReport.read(item.output, locate).errors) {
				lines.push(describe(error.position));
				lines.push("  " + error.message);
				if (error.code != null) {
					lines.push("  code=" + error.code);
					lines.push("  problem=" + error.problem);
					lines.push("  fix=" + error.fix);
				}
				for (note in error.notes) {
					lines.push("  ... " + note.message);
					lines.push("      at " + describe(note.position));
				}
			}
		}
		for (item in TEXTS) {
			lines.push("# PathText: " + item.name);
			lines.push("  in:  " + item.text);
			lines.push("  out: " + PathText.rewrite(item.text, TEXT_ROOTS, name));
		}
		Sys.print(lines.join("\n") + "\n");
	}
}
