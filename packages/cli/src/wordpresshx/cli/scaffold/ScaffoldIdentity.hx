package wordpresshx.cli.scaffold;

import wordpresshx.cli.CliFailure;
import wordpresshx.cli.project.PluginMacroRuntime;
import wordpresshx.cli.project.PluginMarkupCompiler;

class ScaffoldIdentity {
	/** The one WordPress version that this wphx knows: WordPress 7.0. */
	public static inline final PROFILE = "wp70-release";

	static final SLUG = ~/^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
	static final RESERVED = [
		"abstract",
		"break",
		"case",
		"ca" + "st",
		"catch",
		"class",
		"continue",
		"default",
		"do",
		"dynamic",
		"else",
		"enum",
		"extern",
		"extends",
		"false",
		"final",
		"for",
		"from",
		"function",
		"if",
		"implements",
		"import",
		"in",
		"inline",
		"interface",
		"macro",
		"new",
		"null",
		"operator",
		"overload",
		"override",
		"package",
		"private",
		"public",
		"return",
		"static",
		"super",
		"switch",
		"this",
		"throw",
		"to",
		"true",
		"try",
		"typedef",
		"un" + "typed",
		"using",
		"var",
		"while"
	];

	static inline final NAME_RULE = "A name has at most 64 lower-case letters, digits and single hyphens, and starts with a letter, such as recipe-cards.";

	public static function projectId(value:String):String {
		return isProjectId(value) ? value : throw new CliFailure("WPHX3003", "this cannot be the name of a project: " + value, 2, "scaffold-plan", null,
			[NAME_RULE]);
	}

	/** The name of a project that `wphx init` sets up without a name: that of its folder. */
	public static function folderProjectId(folder:String, kind:ScaffoldRequest.ScaffoldKind):String {
		return isProjectId(folder) ? folder : throw new CliFailure("WPHX3003", "this folder's name cannot be the name of a project: " + folder, 2,
			"scaffold-plan", null, [
				"Give the project a name: " + (kind == Plugin ? "`wphx init plugin recipe-cards`." : "`wphx init theme quiet-press`."),
				NAME_RULE
			]);
	}

	static function isProjectId(value:String):Bool {
		return value.length <= 64 && SLUG.match(value);
	}

	public static function profile(value:String):String {
		if (value != PROFILE) {
			throw new CliFailure("WPHX3004", "scaffolding currently supports only the exact wp70-release profile", 2, "scaffold-plan", null, [
				"Use --profile wp70-release; other profiles need their own complete consumer evidence."
			]);
		}
		return value;
	}

	public static function packageName(projectId:String):String {
		final parts = [for (segment in projectId.split("-")) packageSegment(segment)];
		// Escape only a reserved prefix. Keep the slug and the public WordPress names unchanged.
		if (parts[0] == PluginMacroRuntime.API_PACKAGE || PluginMarkupCompiler.reservesPackage(parts.join("/"))) {
			parts[0] += "_site";
		}
		return parts.join(".");
	}

	public static function entryPoint(projectId:String):String {
		return packageName(projectId) + ".Site";
	}

	public static function displayName(projectId:String):String {
		return [
			for (segment in projectId.split("-"))
				segment.charAt(0).toUpperCase() + segment.substr(1)
		].join(" ");
	}

	static function packageSegment(value:String):String {
		final safeStart = value.charAt(0) >= "0" && value.charAt(0) <= "9" ? "p_" + value : value;
		return RESERVED.indexOf(safeStart) >= 0 ? safeStart + "_site" : safeStart;
	}
}
