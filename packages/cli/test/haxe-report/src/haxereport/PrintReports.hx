package haxereport;

import wordpresshx.cli.HaxeReport;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	Prints what HaxeReport reads from hand-written Haxe 4.3 output, for
	packages/cli/scripts/test-diagnostic-positions.py to compare with
	test/haxe-report/expected/reports.txt. The locator stands in for
	CompilerOutput: the project is /project, its state root .wphx, a build
	stage /stage; any other absolute file is external, and a relative file
	is a project file.
**/
final class PrintReports {
	static final CASES:Array<{name:String, output:String}> = [
		{
			name: "a type error with a note, then a second error",
			output: "src/a/Main.hx:7: characters 8-10 : Int should be String\n" + "src/a/Main.hx:7: characters 8-10 : ... For function argument 'x'\n" +
			"src/a/Main.hx:8: characters 3-22 : Int should be String\n"
		},
		{
			name: "a macro error of two lines, and a warning that is not an error",
			output: "/project/src/a/Site.hx:3: characters 1-6 : Warning : (WDeprecated) old\n" + "/project/src/a/Site.hx:9: characters 3-16 : first line\n" +
			"/project/src/a/Site.hx:9: characters 3-16 : ... second line\n"
		},
		{
			name: "a range over several lines",
			output: "/project/src/fixture/markup/InlineViews.hx:13: lines 13-15 : The dynamic block renders with an inline function\n"
		},
		{
			name: "a positionless error",
			output: "Type not found : a.Nope\n"
		},
		{name: "codes in the message, a generated file, a stage and a library",
			output: "/project/src/a/editor/Card.hx:4: characters 10-20 : WPX3207: Slider is not in a component catalog\n"
			+ "/project/.wphx/bootstrap/project.hxml:2: characters 1-5 : WPHX2000 unknown flag\n"
			+ "/stage/source/wordpresshx/WordPress.hx:120: characters 5-9 : generated\n"
			+ "/opt/haxe/haxe_libraries/tink_core/src/tink/core/Future.hx:30: characters 2-12 : external\n"},
		{
			name: "a Windows drive letter in the path",
			output: "C:\\work\\src\\a\\Main.hx:5: characters 2-4 : Unknown identifier : x\n"
		}
	];

	static function locate(file:String):HaxeLocation {
		if (StringTools.startsWith(file, "/project/.wphx/")) {
			return {path: file.substr("/project/".length), origin: SourceOrigin.Generated};
		}
		if (StringTools.startsWith(file, "/project/")) {
			return {path: file.substr("/project/".length), origin: SourceOrigin.Project};
		}
		if (StringTools.startsWith(file, "/stage/")) {
			return {path: file, origin: SourceOrigin.Generated};
		}
		if (StringTools.startsWith(file, "/") || file.indexOf(":\\") == 1) {
			return {path: file, origin: SourceOrigin.External};
		}
		return {path: file, origin: SourceOrigin.Project};
	}

	static function main():Void {
		final lines:Array<String> = [];
		for (item in CASES) {
			lines.push("# " + item.name);
			for (error in HaxeReport.read(item.output, locate)) {
				final position = error.position;
				lines.push(position == null ? "positionless" : [
					position.origin,
					position.path,
					"line=" + position.line,
					"column=" + position.column,
					"endLine=" + position.endLine,
					"endColumn=" + position.endColumn
				].join(" "));
				lines.push("  " + error.message);
				for (note in error.notes) {
					lines.push("  ... " + note);
				}
			}
		}
		Sys.print(lines.join("\n") + "\n");
	}
}
