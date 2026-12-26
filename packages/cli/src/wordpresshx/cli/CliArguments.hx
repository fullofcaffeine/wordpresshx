package wordpresshx.cli;

import wordpresshx.cli.project.ProjectContract;

/** Small closed parser: command first, options in any subsequent position. **/
class CliArguments {
	static final COMMANDS = ["build", "check", "test", "inspect", "clean", "doctor", "dev"];

	public static function parse(arguments:Array<String>):CliInvocation {
		if (arguments.length == 0) {
			throw new CliFailure("WPHX0001", "a command is required", 2, "command", null, ["`wphx --help` lists the commands."]);
		}
		final command = arguments[0];
		if (COMMANDS.indexOf(command) < 0) {
			// `wphx help <word>` comes here when the word names no command.
			throw CommandHelp.unknownCommand(command == "help" && arguments.length > 1 ? arguments[1] : command);
		}
		var projectPath:Null<String> = null;
		var profile:Null<String> = null;
		var json = false;
		var dryRun = false;
		var fresh = false;
		var services:Null<String> = null;
		var targets:Null<Array<TestTarget>> = null;
		var whyPath:Null<String> = null;
		final positionals:Array<String> = [];
		var index = 1;
		while (index < arguments.length) {
			final option = arguments[index];
			switch (option) {
				case "--json":
					if (json) {
						usage(command, "--json may be supplied only once");
					}
					json = true;
					index++;
				case "--dry-run":
					if (dryRun) {
						usage(command, "--dry-run may be supplied only once");
					}
					dryRun = true;
					index++;
				case "--fresh":
					if (fresh) {
						usage(command, "--fresh may be supplied only once");
					}
					fresh = true;
					index++;
				case "--project", "--profile", "--services", "--targets":
					if (index + 1 >= arguments.length) {
						usage(command, "missing value for " + option);
					}
					final value = arguments[index + 1];
					switch (option) {
						case "--project":
							if (projectPath != null) {
								usage(command, "--project may be supplied only once");
							}
							projectPath = value;
						case "--profile":
							if (profile != null || !ProjectContract.STABLE_ID.match(value)) {
								usage(command, "--profile requires one stable profile ID");
							}
							profile = value;
						case "--services":
							if (services != null || value != "none") {
								usage(command, "--services currently accepts only none");
							}
							services = value;
						case "--targets":
							targets = readTargets(command, value, targets);
						case _:
					}
					index += 2;
				case "--why":
					if (command != "inspect" || whyPath != null || index + 1 >= arguments.length) {
						usage(command, "--why requires one generated path and is supported only by inspect");
					}
					whyPath = arguments[index + 1];
					index += 2;
				case _ if (StringTools.startsWith(option, "--services=")):
					final value = option.substr("--services=".length);
					if (services != null || value != "none") {
						usage(command, "--services currently accepts only none");
					}
					services = value;
					index++;
				case _ if (StringTools.startsWith(option, "--targets=")):
					targets = readTargets(command, option.substr("--targets=".length), targets);
					index++;
				case _ if (StringTools.startsWith(option, "--")):
					usage(command, "unknown option: " + option, option.split("=")[0]);
				case _:
					positionals.push(option);
					index++;
			}
		}
		if (dryRun && command != "build") {
			usage(command, "--dry-run is supported by build; check and doctor are already read-only");
		}
		if (services != null && command != "dev") {
			usage(command, "--services is supported only by dev");
		}
		if (fresh && (command != "dev" || services != null)) {
			usage(command, "--fresh is supported only by dev with its WordPress site, so not with --services=none");
		}
		if (targets != null && command != "test") {
			usage(command, "--targets is supported only by test");
		}
		if (command != "inspect" && positionals.length != 0) {
			usage(command, command + " does not accept positional arguments");
		}
		if (whyPath != null) {
			if (positionals.length != 0) {
				usage(command, "inspect --why cannot be combined with an inspect topic");
			}
			positionals.push("provenance");
			positionals.push(whyPath);
		}
		return new CliInvocation(command, projectPath, profile, json, dryRun, services, fresh, targets ?? [Interp], positionals);
	}

	static function readTargets(command:String, value:String, earlier:Null<Array<TestTarget>>):Array<TestTarget> {
		if (earlier != null) {
			usage(command, "--targets may be supplied only once");
		}
		return TestTarget.parse(value) ?? usage(command, "--targets takes interp, php and node, each once, with commas between them");
	}

	static function usage<T>(command:String, message:String, ?unknownOption:String):T {
		throw new CliFailure("WPHX0001", message, 2, "command", null, CommandHelp.fix(command, unknownOption));
	}
}
