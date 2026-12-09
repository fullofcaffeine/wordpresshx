package wordpresshx.cli.project;

import js.Syntax;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;

typedef DoctorResult = {
	final report:JsonValue;
	final passed:Bool;
	final status:String;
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
**/
class Doctor {
	static final LIX_CLI_BY_PACKAGE:Map<String, String> = ["15.12.4" => "15.12.2"];

	public static function inspect(context:ProjectContext):DoctorResult {
		final checks:Array<DoctorCheck> = [];
		var passed = true;
		final components = new Map<String, JsonValue>();
		for (component in ProjectContract.array(context.lock, "components", "project lock", "profile-resolution")) {
			components.set(ProjectContract.string(component, "id", "project lock component", "profile-resolution"), component);
		}

		final nodeActual:String = Syntax.code("process.versions.node");
		checks.push(tested("runtime.node", "Node", SupportedToolchain.NODE, nodeActual));
		final haxeExpected = version(components, "compiler.haxe");
		final haxeActual = CompilerRunner.version("haxe");
		passed = add(checks, "compiler.haxe", haxeExpected, haxeActual, "Restore the project-local Haxe 4.3.7/Lix scope.") && passed;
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
			passed = add(checks, "tool.lix-cli", lixExpected, lixActual, "Restore Lix package "
				+ lixPackage
				+ " (reported CLI "
				+ lixExpected
				+ ").")
				&& passed;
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
			checks: checks
		};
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
