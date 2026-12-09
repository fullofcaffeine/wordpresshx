package supportedtoolchain;

import wordpresshx.cli.project.SupportedToolchain;

/**
	Hand-written versions against the supported Node and npm ranges
	(SupportedToolchain). packages/cli/scripts/test.sh runs it on the Haxe
	interpreter; it exits 1 and names every version that is judged wrongly.
**/
final class CheckRanges {
	static final NODE_CASES:Array<{version:String, supported:Bool}> = [
		{version: "22.17.0", supported: true},
		{version: "v22.17.0", supported: true},
		{version: "22.17.1", supported: true},
		{version: "22.22.0", supported: true},
		{version: "22.24.0", supported: true},
		{version: "22.16.9", supported: false},
		{version: "22.14.0", supported: false},
		{version: "24.11.0", supported: true},
		{version: "24.18.1", supported: true},
		{version: "24.10.9", supported: false},
		{version: "26.1.0", supported: true},
		{version: "26.15.0", supported: true},
		{version: "26.0.9", supported: false},
		{version: "20.19.3", supported: false},
		{version: "23.11.0", supported: false},
		{version: "25.2.1", supported: false},
		{version: "27.0.0", supported: false},
		{version: "27.0.0-alpha.0", supported: false},
		{version: "22.17", supported: false},
		{version: "", supported: false}
	];
	static final NPM_CASES:Array<{version:String, supported:Bool}> = [
		{version: "10.9.2", supported: true},
		{version: "10.9.9", supported: true},
		{version: "10.10.0", supported: true},
		{version: "10.9.1", supported: false},
		{version: "10.8.2", supported: false},
		{version: "11.0.0", supported: true},
		{version: "11.21.3", supported: true},
		{version: "12.2.3", supported: false},
		{version: "9.9.9", supported: false}
	];

	static function main():Void {
		final wrong:Array<String> = [];
		if (SupportedToolchain.range(SupportedToolchain.NODE) != "^22.17.0 || ^24.11.0 || ^26.1.0") {
			wrong.push("Node range text: " + SupportedToolchain.range(SupportedToolchain.NODE));
		}
		if (SupportedToolchain.range(SupportedToolchain.NPM) != "^10.9.2 || ^11.0.0") {
			wrong.push("npm range text: " + SupportedToolchain.range(SupportedToolchain.NPM));
		}
		for (item in NODE_CASES) {
			if (SupportedToolchain.accepts(SupportedToolchain.NODE, item.version) != item.supported) {
				wrong.push("Node " + item.version + " should be " + (item.supported ? "supported" : "unsupported"));
			}
		}
		for (item in NPM_CASES) {
			if (SupportedToolchain.accepts(SupportedToolchain.NPM, item.version) != item.supported) {
				wrong.push("npm " + item.version + " should be " + (item.supported ? "supported" : "unsupported"));
			}
		}
		if (wrong.length > 0) {
			Sys.println(wrong.join("\n"));
			Sys.exit(1);
		}
		Sys.println("supported Node and npm ranges: " + (NODE_CASES.length + NPM_CASES.length) + " versions judged as written");
	}
}
