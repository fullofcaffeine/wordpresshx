package wordpresshx.cli.project;

import haxe.Exception;
import js.Syntax;
import js.lib.Error;
import js.node.Fs;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.setup.InstalledTools;

typedef DoctorResult = {
	final report:JsonValue;
	final passed:Bool;
	final status:String;

	/** The exit status that says what to repair: 0 when it passed, 6 for a tool, 3 for only a changed generated file. */
	final exitStatus:Int;

	final checks:Array<DoctorCheck>;
}

typedef DoctorCheck = {
	final id:String;
	final expected:String;
	final actual:String;

	/** `passed`, `failed`, or `warning`: the tool runs, but at a version outside the supported range. */
	final status:String;

	final remediation:String;

	/** For a warning, what the build reports, such as `Node 20.19.3 is outside the supported range (...)`; null otherwise. */
	final warning:Null<String>;

	final json:JsonValue;
}

/**
	Read-only diagnosis of the toolchain and the owned files; it never
	installs or recovers. Haxe and Lix must be the exact locked versions.
	Node and npm may be any version in the supported range (SupportedToolchain);
	outside it, the check is a warning and the diagnosis still passes.

	The tool checks start `haxe`, `npm` and `lix` (each a Node program when
	installed with npm: 0.6-1.1 s together on a busy machine), so a process
	runs them once and reuses a passing result while nothing they depend on
	has changed (see `toolKey`). `wphx build`, `check` and `doctor` inspect
	once per process anyway; `wphx dev` inspects before every build, and
	runs the tools again after a change to `.haxerc`, the project lock, or
	one of the three tools. The owned-file check runs every time, and so does
	the look for the folders of `wphx setup` (InstalledTools).
**/
class Doctor {
	static inline final RUN_SETUP = "Run `wphx setup`.";
	static final LIX_CLI_BY_PACKAGE:Map<String, String> = ["15.12.4" => "15.12.2"];

	/** The tool checks of the last passing diagnosis of this process, with the `toolKey` they were made under. */
	static var passedTools:Null<PassedTools> = null;

	public static function inspect(context:ProjectContext):DoctorResult {
		final components = new Map<String, JsonValue>();
		for (component in ProjectContract.array(context.lock, "components", "project lock", "profile-resolution")) {
			components.set(ProjectContract.string(component, "id", "project lock component", "profile-resolution"), component);
		}
		final key = toolKey(context);
		final reusable = passedTools;
		final checks:Array<DoctorCheck> = if (key != null && reusable != null && reusable.key == key) {
			reusable.checks.copy();
		} else {
			final tools = inspectTools(components);
			passedTools = key != null && tools.passed ? {key: key, checks: tools.checks.copy()} : passedTools;
			tools.checks;
		};
		var passed = [for (check in checks) if (check.status == "failed") check].length == 0;

		for (tool in InstalledTools.state()) {
			checks.push(check("setup." + tool.name, "installed by wphx setup", (tool.installed ? "in " : "not installed in ") + tool.folder,
				tool.installed ? "passed" : "failed", tool.installed ? "No action required." : RUN_SETUP));
			passed = passed && tool.installed;
		}
		final toolsPassed = passed;
		final others = InstalledTools.otherFolders();
		if (others.length > 0) {
			checks.push(check("setup.other-folders", "tools of other wphx versions, or none", others.join(", "), "passed",
				"Delete them when you use no other version of wphx."));
		}

		try {
			final manifest = OwnershipPreflight.inspect(context);
			checks.push(check("ownership.current", "exact manifest-owned bytes",
				manifest == null ? "no published generation" : "manifest " + manifest.manifestDigest, "passed", "No action required."));
		} catch (failure:CliFailure) {
			checks.push(check("ownership.current", "exact manifest-owned bytes", failure.code + ": " + failure.message, "failed",
				failure.remediations.length == 0 ? "Diagnose the ownership manifest." : failure.remediations[0]));
			passed = false;
		}
		checks.sort((left, right) -> ProjectJson.compareText(left.id, right.id));
		final status = passed ? "passed" : "failed";
		final report = OwnershipJson.object([
			"schema" => "wordpress-hx.doctor.v1",
			"projectId" => ProjectContract.string(context.bootstrap.config, "projectId", "project configuration"),
			"profile" => context.profileId(),
			"fingerprint" => context.fingerprint(),
			"status" => status,
			"checks" => [for (check in checks) check.json]
		]);
		return {
			report: report,
			passed: passed,
			status: status,
			exitStatus: passed ? 0 : toolsPassed ? 3 : 6,
			checks: checks
		};
	}

	/** Node, and the versions that `haxe`, `npm` and `lix` on PATH report, against the project lock. */
	static function inspectTools(components:Map<String, JsonValue>):{checks:Array<DoctorCheck>, passed:Bool} {
		final checks:Array<DoctorCheck> = [];
		var passed = true;
		final nodeActual:String = Syntax.code("process.versions.node");
		checks.push(tested("runtime.node", "Node", SupportedToolchain.NODE, nodeActual));
		final haxeExpected = version(components, "compiler.haxe");
		if (InstalledTools.setupIsDue()) {
			// Lix would download Haxe now, without a word.
			checks.push(check("compiler.haxe", haxeExpected, "not run before wphx setup", "failed", RUN_SETUP));
			passed = false;
		} else {
			passed = add(checks, "compiler.haxe", haxeExpected, CompilerRunner.version("haxe"), installLix(components) + " Then run `wphx setup`.")
				&& passed;
		}
		final npmActual = CompilerRunner.version("npm");
		if (npmActual == null) {
			checks.push(check("tool.npm", SupportedToolchain.range(SupportedToolchain.NPM), "not found", "failed",
				"Run wphx with a Node installation that includes npm."));
			passed = false;
		} else {
			checks.push(tested("tool.npm", "npm", SupportedToolchain.NPM, npmActual));
		}
		final lixPackage = version(components, "tool.lix");
		final lixExpected = LIX_CLI_BY_PACKAGE.get(lixPackage);
		final lixActual = CompilerRunner.version("lix");
		if (lixExpected == null) {
			checks.push(check("tool.lix", "known CLI mapping for package " + lixPackage, lixActual, "failed",
				"Upgrade the CLI adapter before accepting a different Lix package version."));
			passed = false;
		} else {
			passed = add(checks, "tool.lix-cli", lixExpected, lixActual, installLix(components)) && passed;
		}
		return {checks: checks, passed: passed};
	}

	/**
		What the tool checks depend on, besides the Node of this process: the
		project lock, the `.haxerc` that the Lix `haxe` shim reads (the
		nearest one at or above the working directory the checks run in), PATH,
		and the path, real path, size and modification time of the first
		`haxe`, `npm` and `lix` on PATH, so that a reinstalled tool counts as
		a change. Null when part of it cannot be read; the tools then run.
	**/
	static function toolKey(context:ProjectContext):Null<String> {
		try {
			final nodeProcess = NodeGlobals.process();
			final parts = [
				ProjectContract.string(context.lock, "lockDigest", "project lock", "profile-resolution"),
				nodeProcess.env.get("PATH") == null ? "" : nodeProcess.env.get("PATH")
			];
			final haxerc = LixHaxeBinary.nearestConfig(nodeProcess.cwd(), LixHaxeBinary.haxeRoot());
			parts.push(haxerc);
			parts.push(Fs.existsSync(haxerc) ? Fs.readFileSync(haxerc).toString("base64") : "absent");
			for (tool in ["haxe", "npm", "lix"]) {
				final path = LixHaxeBinary.firstOnPath(tool);
				if (path == null) {
					parts.push(tool + " absent");
					continue;
				}
				final real = Fs.realpathSync(path);
				final stats = Fs.statSync(real);
				parts.push([tool, path, real, Std.string(stats.size), Std.string(stats.mtime.getTime())].join(" "));
			}
			return parts.join("\x00");
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/** Lix brings the `haxe` command, which runs the Haxe version that the project names in `.haxerc`. */
	static function installLix(components:Map<String, JsonValue>):String {
		return "Run `npm install --global lix@" + version(components, "tool.lix") + "`.";
	}

	static function version(components:Map<String, JsonValue>, id:String):String {
		final component = components.get(id);
		if (component == null) {
			throw new CliFailure("WPHX1014", "project lock is missing component " + id, 3, "profile-resolution");
		}
		return ProjectContract.string(component, "version", "project lock component", "profile-resolution");
	}

	/** A check that passes in the supported range and warns outside it. */
	static function tested(id:String, tool:String, floors:Array<SupportedToolchain.VersionFloor>, actual:String):DoctorCheck {
		final range = SupportedToolchain.range(floors);
		if (SupportedToolchain.accepts(floors, actual)) {
			return check(id, range, actual, "passed", "No action required.");
		}
		return check(id, range, actual, "warning", remediation(tool + " " + actual), tool
			+ " "
			+ actual
			+ " is outside the supported range ("
			+ range
			+ ")");
	}

	/** The fix for a Node or npm outside the supported range: the range, and the exact versions CI checks. */
	static function remediation(found:String):String {
		final checked = SupportedToolchain.CHECKED_NODE;
		final newest = checked[checked.length - 1];
		return "Use a Node in the supported range, " + SupportedToolchain.range(SupportedToolchain.NODE) + ", which ships a supported npm; CI checks Node "
			+ checked.slice(0, -1).join(", ") + " and " + newest + ", for example `nvm install " + newest + "`. wphx may work on " + found
			+ ", but no check runs on it.";
	}

	static function add(checks:Array<DoctorCheck>, id:String, expected:String, actual:Null<String>, remediation:String):Bool {
		final ok = actual == expected;
		checks.push(check(id, expected, actual == null ? "not found" : actual, ok ? "passed" : "failed", ok ? "No action required." : remediation));
		return ok;
	}

	static function check(id:String, expected:String, actual:String, status:String, remediation:String, ?warning:String):DoctorCheck {
		return {
			id: id,
			expected: expected,
			actual: actual,
			status: status,
			remediation: remediation,
			warning: warning,
			json: OwnershipJson.object([
				"id" => id,
				"expected" => expected,
				"actual" => actual,
				"status" => status,
				"remediation" => remediation
			])
		};
	}
}

private typedef PassedTools = {
	final key:String;
	final checks:Array<DoctorCheck>;
}
