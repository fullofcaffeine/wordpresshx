package wordpresshx.cli.project;

/** The lowest supported version of one release line: the line's versions from it upward are in the range. */
typedef VersionFloor = {
	final major:Int;
	final minor:Int;
	final patch:Int;
}

/**
	The supported Node and npm versions (wordpresshx-sdk-plan.6.2): Node
	`^22.17.0 || ^24.11.0 || ^26.1.0`, with the npm each of them ships,
	`^10.9.2 || ^11.0.0`.

	CI checks three exact versions: every job runs Node 22.17.0 with npm
	10.9.2, and the `node-range` job runs the README quick start on Node
	24.24.0 and 26.1.0 with their npm 11, where it also checks that the plugin
	it builds has the same bytes as a build on 22.17.0. Other versions in the
	range are expected to work, as patch releases of a Node line normally do,
	but no check runs on them. Outside the range, `wphx doctor` and the build
	preflight warn and continue (Doctor); nothing refuses to run.
**/
class SupportedToolchain {
	public static final NODE:Array<VersionFloor> = [
		{major: 22, minor: 17, patch: 0},
		{major: 24, minor: 11, patch: 0},
		{major: 26, minor: 1, patch: 0}
	];
	public static final NPM:Array<VersionFloor> = [{major: 10, minor: 9, patch: 2}, {major: 11, minor: 0, patch: 0}];

	/**
		The exact Node versions CI runs: 22.17.0 in every job, and the
		`node-range` matrix of .github/workflows/repository.yml.
		scripts/examples/test-node-range.py checks that doctor names the
		matrix version it runs on.
	**/
	public static final CHECKED_NODE:Array<String> = ["22.17.0", "24.24.0", "26.1.0"];

	static final RELEASE = ~/^v?([0-9]+)\.([0-9]+)\.([0-9]+)$/;

	/** The range as package.json `engines` and doctor write it: `^22.17.0 || ^24.11.0 || ^26.1.0`. */
	public static function range(floors:Array<VersionFloor>):String {
		return [for (floor in floors) "^" + floor.major + "." + floor.minor + "." + floor.patch].join(" || ");
	}

	/**
		Whether `version` (`22.17.0`, or `v22.17.0` as `node --version` prints
		it) is in the line of one of `floors` and at or above that floor. A
		pre-release such as `27.0.0-alpha.1`, or text that is not a version, is
		not.
	**/
	public static function accepts(floors:Array<VersionFloor>, version:String):Bool {
		if (!RELEASE.match(version)) {
			return false;
		}
		final major = Std.parseInt(RELEASE.matched(1));
		final minor = Std.parseInt(RELEASE.matched(2));
		final patch = Std.parseInt(RELEASE.matched(3));
		if (major == null || minor == null || patch == null) {
			return false;
		}
		for (floor in floors) {
			if (floor.major == major) {
				return minor > floor.minor || (minor == floor.minor && patch >= floor.patch);
			}
		}
		return false;
	}
}
