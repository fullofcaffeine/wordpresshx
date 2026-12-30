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
		final mode = command == "new" ? NewProject : ExistingProject;
		switch mode {
			case NewProject if (positionals.length != 2):
				return usage(command, "new needs what to make and its name, such as `wphx new plugin recipe-cards`");
			case ExistingProject if (positionals.length < 1 || positionals.length > 2):
				return usage(command, "init needs a plugin or theme and accepts one optional project name");
			case _:
		}
		final kind:ScaffoldKind = switch positionals[0] {
			case "plugin": Plugin;
			case "theme": Theme;
			case "site":
				throw new CliFailure("WPHX3002", "wphx cannot create a complete site yet", 2, "scaffold-plan", null, CommandHelp.fix(command));
			case other if (mode == NewProject && KNOWN_UNAVAILABLE.indexOf(other) >= 0):
				throw new CliFailure("WPHX3002", "wphx new cannot make a " + other + " project yet", 2, "scaffold-plan", null, [
					"Use `wphx new plugin <name>`; a block belongs to a plugin. For a classic theme use `wphx new theme <name>`."
				]);
			case other:
				return usage(command, "wphx " + command + " needs a plugin or theme, got " + other);
		};
		final name = positionals.length == 2 ? ScaffoldIdentity.projectId(positionals[1]) : null;
		return new ScaffoldRequest(mode, kind, name, profile, projectPath, dryRun, json);
	}

	static function usage<T>(command:String, message:String, ?unknownOption:String):T {
		throw new CliFailure("WPHX3001", message, 2, "scaffold-plan", null, CommandHelp.fix(command, unknownOption));
	}
}
