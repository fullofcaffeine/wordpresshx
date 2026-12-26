package wordpresshx.cli.scaffold;

import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CommandHelp;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldKind;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldMode;

/** Closed parser for project-creation mutations. */
class ScaffoldArguments {
	static final KNOWN_UNAVAILABLE = ["island", "mu-plugin", "block", "block-collection", "solution"];

	public static function parse(arguments:Array<String>):ScaffoldRequest {
		if (arguments.length == 0) {
			return usage("new", "a scaffold command is required");
		}
		final command = arguments[0];
		if (command != "new" && command != "init") {
			return usage("new", "unsupported scaffold command: " + command);
		}
		var profile = "wp70-release";
		var projectPath:Null<String> = null;
		var profileSeen = false;
		var dryRun = false;
		var json = false;
		final positionals:Array<String> = [];
		var index = 1;
		while (index < arguments.length) {
			final argument = arguments[index];
			switch argument {
				case "--dry-run":
					if (dryRun) {
						return usage(command, "--dry-run may be supplied only once");
					}
					dryRun = true;
					index++;
				case "--json":
					if (json) {
						return usage(command, "--json may be supplied only once");
					}
					json = true;
					index++;
				case "--profile", "--project":
					if (index + 1 >= arguments.length) {
						return usage(command, "missing value for " + argument);
					}
					final value = arguments[index + 1];
					if (argument == "--profile") {
						if (profileSeen) {
							return usage(command, "--profile may be supplied only once");
						}
						profileSeen = true;
						profile = ScaffoldIdentity.profile(value);
					} else {
						if (projectPath != null || value.length == 0) {
							return usage(command, "--project requires one directory");
						}
						projectPath = value;
					}
					index += 2;
				case _ if (StringTools.startsWith(argument, "--")):
					return usage(command, "unknown option: " + argument, argument.split("=")[0]);
				case _:
					positionals.push(argument);
					index++;
			}
		}
		ScaffoldIdentity.profile(profile);
		if (command == "new") {
			if (positionals.length != 2) {
				return usage(command, "new needs what to make and its name, such as `wphx new plugin recipe-cards`");
			}
			final kind = positionals[0];
			final scaffoldKind = switch kind {
				case "site": Site;
				case "plugin": Plugin;
				case "theme": Theme;
				case _: null;
			};
			if (scaffoldKind == null) {
				if (KNOWN_UNAVAILABLE.indexOf(kind) >= 0) {
					throw new CliFailure("WPHX3002", "wphx new cannot make a " + kind + " project yet", 2, "scaffold-plan", null, [
						"Use `wphx new plugin <name>`; a block belongs to a plugin. For a classic theme use `wphx new theme <name>`."
					]);
				}
				return usage(command, "wphx new makes a plugin, a theme or a site, not: " + kind);
			}
			return new ScaffoldRequest(NewProject, scaffoldKind, ScaffoldIdentity.projectId(positionals[1]), profile, projectPath, dryRun, json);
		}
		if (positionals.length > 1) {
			return usage(command, "init accepts at most one project name");
		}
		final requested = positionals.length == 0 ? null : ScaffoldIdentity.projectId(positionals[0]);
		return new ScaffoldRequest(ExistingProject, Site, requested, profile, projectPath, dryRun, json);
	}

	static function usage<T>(command:String, message:String, ?unknownOption:String):T {
		throw new CliFailure("WPHX3001", message, 2, "scaffold-plan", null, CommandHelp.fix(command, unknownOption));
	}
}
