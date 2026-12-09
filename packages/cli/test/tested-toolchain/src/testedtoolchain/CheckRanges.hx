package testedtoolchain;

import wordpresshx.cli.project.TestedToolchain;

/**
	Hand-written versions against the tested Node and npm ranges
	(TestedToolchain). packages/cli/scripts/test.sh runs it on the Haxe
	interpreter; it exits 1 and names every version that is judged wrongly.
**/
final class CheckRanges {
	static final NODE_CASES:Array<{version:String, tested:Bool}> = [
		{version: "22.17.0", tested: true},
		{version: "v22.17.0", tested: true},
		{version: "22.17.1", tested: true},
		{version: "22.22.0", tested: true},
		{version: "22.24.0", tested: true},
		{version: "22.16.9", tested: false},
		{version: "22.14.0", tested: false},
		{version: "24.11.0", tested: true},
		{version: "24.18.1", tested: true},
		{version: "24.10.9", tested: false},
		{version: "26.1.0", tested: true},
		{version: "26.15.0", tested: true},
		{version: "26.0.9", tested: false},
		{version: "20.19.3", tested: false},
		{version: "23.11.0", tested: false},
		{version: "25.2.1", tested: false},
		{version: "27.0.0", tested: false},
		{version: "27.0.0-alpha.0", tested: false},
		{version: "22.17", tested: false},
		{version: "", tested: false}
	];
	static final NPM_CASES:Array<{version:String, tested:Bool}> = [
		{version: "10.9.2", tested: true},
		{version: "10.9.9", tested: true},
		{version: "10.10.0", tested: true},
		{version: "10.9.1", tested: false},
		{version: "10.8.2", tested: false},
		{version: "11.0.0", tested: true},
		{version: "11.21.3", tested: true},
		{version: "12.2.3", tested: false},
		{version: "9.9.9", tested: false}
	];

	static function main():Void {
		final wrong:Array<String> = [];
		if (TestedToolchain.range(TestedToolchain.NODE) != "^22.17.0 || ^24.11.0 || ^26.1.0") {
			wrong.push("Node range text: " + TestedToolchain.range(TestedToolchain.NODE));
		}
		if (TestedToolchain.range(TestedToolchain.NPM) != "^10.9.2 || ^11.0.0") {
			wrong.push("npm range text: " + TestedToolchain.range(TestedToolchain.NPM));
		}
		for (item in NODE_CASES) {
			if (TestedToolchain.accepts(TestedToolchain.NODE, item.version) != item.tested) {
				wrong.push("Node " + item.version + " should be " + (item.tested ? "tested" : "untested"));
			}
		}
		for (item in NPM_CASES) {
			if (TestedToolchain.accepts(TestedToolchain.NPM, item.version) != item.tested) {
				wrong.push("npm " + item.version + " should be " + (item.tested ? "tested" : "untested"));
			}
		}
		if (wrong.length > 0) {
			Sys.println(wrong.join("\n"));
			Sys.exit(1);
		}
		Sys.println("tested Node and npm ranges: " + (NODE_CASES.length + NPM_CASES.length) + " versions judged as written");
	}
}
