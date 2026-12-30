package wordpresshx.cli;

private typedef HelpLine = {
	/** What to type, such as `--project <folder>`. */
	final use:String;

	final text:String;
}

private typedef CommandText = {
	final name:String;

	/** The command's lines in `wphx --help`. */
	final overview:Array<HelpLine>;

	/** Every form of the command, without `wphx`. */
	final uses:Array<String>;

	/** What it does, in full sentences. */
	final about:Array<String>;

	final options:Array<HelpLine>;
}

private typedef CommandGroup = {
	final title:String;
	final commands:Array<CommandText>;
}

/**
	The commands of wphx and their options, in one table: `wphx --help` and `wphx <command> --help` print it, and an error about the
	command line takes its fix from it.
**/
class CommandHelp {
	static final PROJECT:HelpLine = {use: "--project <folder>", text: "The project; without it, the one in or above the current folder"};
	static final JSON:HelpLine = {use: "--json", text: "Print one JSON object for each line, for a script or an AI agent"};

	static final GROUPS:Array<CommandGroup> = [
		{
			title: "Start",
			commands: [
				{
					name: "setup",
					overview: [{use: "setup", text: "Download what a build needs, once for this computer"}],
					uses: ["setup"],
					about: [
						"Downloads Haxe and its libraries, the bundler of WordPress and the PHP checks, once for this computer.",
						"What is there already stays. No other command downloads tools.",
						"For its WordPress site, `wphx dev` has Docker download the images of WordPress and MariaDB once."
					],
					options: []
				},
				{
					name: "new",
					overview: [
						{use: "new plugin <name>", text: "Make a folder with a new plugin"},
						{use: "new theme <name>", text: "Make a folder with a new classic theme"}
					],
					uses: ["new plugin <name> [options]", "new theme <name> [options]"],
					about: [
						"Makes a folder <name> with a project that already builds. A name has lowercase words with hyphens, such as recipe-cards."
					],
					options: [
						{
							use: "--project <folder>",
							text: "Where to make the new folder; without it, in the current folder"
						},
						{use: "--dry-run", text: "Only list the files; write nothing"},
						{use: "--json", text: "Print one JSON object with every file and its SHA-256"}
					]
				},
				{
					name: "init",
					overview: [
						{use: "init plugin [name]", text: "Start a plugin in this folder"},
						{use: "init theme [name]", text: "Start a classic theme in this folder"}
					],
					uses: ["init plugin [name] [options]", "init theme [name] [options]"],
					about: [
						"Uses the folder name unless you give a name such as recipe-cards. Use --dry-run to preview the files.",
						"Keeps existing VS Code settings and updates only the managed block in an existing .gitignore. Other file conflicts stop the command."
					],
					options: [
						{
							use: "--project <folder>",
							text: "The folder to add the files to; without it, the current folder"
						},
						{use: "--dry-run", text: "Only list the files; write nothing"},
						{use: "--json", text: "Print one JSON object with every file and its SHA-256"}
					]
				}
			]
		},
		{
			title: "Work",
			commands: [
				{
					name: "dev",
					overview: [
						{
							use: "dev",
							text: "Build on each save, and try the plugin in a WordPress site"
						}
					],
					uses: ["dev [options]"],
					about: [
						"Builds the project, builds it again on each save, and runs a local WordPress site with the plugin, until you press Ctrl-C.",
						"The site needs Docker. Its content and its admin password stay for the next time. A theme is built, but gets no site yet."
					],
					options: [
						{
							use: "--fresh",
							text: "Delete the site and its content, and start with a new one"
						},
						{use: "--services=none", text: "Only build on each save, without the WordPress site"},
						PROJECT,
						JSON
					]
				},
				{
					name: "check",
					overview: [{use: "check", text: "Do everything that a build checks, and publish no files"}],
					uses: ["check [options]"],
					about: [
						"Does everything that a build checks: the Haxe, the PHP and the scripts. It leaves build/ and dist/ as they are.",
						"It ends with status 0 when all is well, 5 when your code needs a change, 6 when a tool is missing or did not start,",
						"3 when a file of the setup or a built file needs a repair, and 2 when there is no project here."
					],
					options: [PROJECT, JSON]
				},
				{
					name: "test",
					overview: [{use: "test", text: "Run the tests in test/, without WordPress"}],
					uses: ["test [options]"],
					about: [
						"Runs each public static function without parameters of the classes in test/ whose name ends with Test. A test fails when it throws."
					],
					options: [
						{
							use: "--targets interp,php,node",
							text: "Run them also as PHP and as JavaScript; without it, only interp, Haxe's interpreter"
						},
						PROJECT,
						JSON
					]
				},
				{
					name: "build",
					overview: [
						{use: "build", text: "Check the project, then write the plugin or theme and its ZIP"}
					],
					uses: ["build [options]"],
					about: [
						"Checks the project, then writes the plugin or theme in build/wordpress/ and its ZIP in dist/. A build that fails changes neither."
					],
					options: [
						{
							use: "--dry-run",
							text: "Do everything but write the files"
						},
						PROJECT,
						JSON
					]
				}
			]
		},
		{
			title: "Find out more",
			commands: [
				{
					name: "doctor",
					overview: [
						{use: "doctor", text: "Check a project's setup and tools, and say how to repair what is wrong"}
					],
					uses: ["doctor [options]"],
					about: [
						"Checks the setup of the project in this folder, its built files, and Node, npm, Haxe, Lix and what `wphx setup` installed.",
						"It says how to repair what is wrong, and changes nothing. It does not check PHP, or the Docker that `wphx dev` uses."
					],
					options: [PROJECT, JSON]
				},
				{
					name: "trace",
					overview: [
						{use: "trace <file>", text: "Show the Haxe lines of an error in the browser or in PHP"}
					],
					uses: ["trace <file or -> [options]"],
					about: [
						"Reads an error with its stack from a file, or from standard input with -, and shows the Haxe line of each place in a script or a PHP file of the project."
					],
					options: [
						{
							use: "--maps <folder>",
							text: "The source maps of the build that the site runs; without it, those of the last build here"
						},
						PROJECT
					]
				},
				{
					name: "lock",
					overview: [
						{
							use: "lock",
							text: "Accept a changed wordpress-hx.json, or another version of wphx"
						}
					],
					uses: ["lock [options]"],
					about: [
						"Writes .wphx/project.lock.json for this wphx and for wordpress-hx.json as it is now, and the two files that follow from it:",
						".wphx/bootstrap/project.hxml and .haxerc. A build refuses a lock that does not fit, so a project never moves to other tools",
						"by itself. Run it after you change wordpress-hx.json or install another wphx, and commit what it changed."
					],
					options: [PROJECT]
				},
				{
					name: "inspect",
					overview: [
						{use: "inspect", text: "Show the project, what a build reads, or where a built file comes from"}
					],
					uses: [
						"inspect [project|inputs|build] [options]",
						"inspect --why <built file> [options]"
					],
					about: [
						"Shows the project, the files and tools that a build reads (inputs), or the last build (build)."
					],
					options: [
						{
							use: "--why <built file>",
							text: "Show what a file in the build folder was made from"
						},
						PROJECT,
						JSON
					]
				},
				{
					name: "clean",
					overview: [{use: "clean", text: "Delete the built files"}],
					uses: ["clean [options]"],
					about: ["Deletes the files that wphx built, and no other file."],
					options: [PROJECT, JSON]
				},
				{
					name: "generated-output",
					overview: [
						{
							use: "generated-output",
							text: "Keep the built files in Git, or check them there"
						}
					],
					uses: [
						"generated-output enable --root <id> [options]",
						"generated-output check [options]"
					],
					about: [
						"Git leaves built files out. `enable` makes it keep those of an output root of wordpress-hx.json, such as wordpress, and",
						"writes a GitHub workflow that runs `check`: it fails when the files in Git are not the ones that a build writes.",
						"Commit everything before you run one of them."
					],
					options: [
						{
							use: "--root <id>",
							text: "The output root to keep; only for enable, and more than once for more roots"
						},
						{use: "--dry-run", text: "Only show the change; only for enable"},
						PROJECT,
						JSON
					]
				}
			]
		}
	];

	/** What the command line asks for with `help`, `--help` or `-h`; null when it does not ask for help, or names no command. */
	public static function asked(arguments:Array<String>):Null<String> {
		if (arguments.length == 0) {
			return null;
		}
		final byWord = arguments[0] == "help";
		if (!byWord && arguments.indexOf("--help") < 0 && arguments.indexOf("-h") < 0) {
			return null;
		}
		final name = byWord ? arguments[1] : arguments[0];
		if (name == null || StringTools.startsWith(name, "-")) {
			return overview();
		}
		final command = find(name);
		return command == null ? null : page(command);
	}

	/** The error for a first word that is no command. */
	public static function unknownCommand(typed:String):CliFailure {
		return new CliFailure("WPHX0001", "unknown command: " + typed, 2, "command", null,
			meant("wphx ", typed, [for (command in commands()) command.name]).concat(["`wphx --help` lists the commands."]));
	}

	/** The fix of a command line that `command` does not accept: its options, after the one that `unknown` looks like. */
	public static function fix(command:String, ?unknown:String):Array<String> {
		final text = find(command);
		if (text == null) {
			return ["`wphx --help` lists the commands."];
		}
		final suggestion = unknown == null ? [] : meant("", unknown, [for (option in text.options) optionName(option.use)]);
		return suggestion.concat([
			"Use: " + [for (use in text.uses) "wphx " + use].join(", or ") + ". `wphx " + text.name + " --help` shows the options."
		]);
	}

	static function commands():Array<CommandText> {
		return [for (group in GROUPS) for (command in group.commands) command];
	}

	static function find(name:String):Null<CommandText> {
		for (command in commands()) {
			if (command.name == name) {
				return command;
			}
		}
		return null;
	}

	static function overview():String {
		final lines = [
			"WordPressHx " + WphxVersion.CURRENT + ": WordPress plugins and themes in typed Haxe",
			"",
			"Usage: wphx <command> [options]"
		];
		for (group in GROUPS) {
			lines.push("");
			lines.push(group.title);
			for (line in table([for (command in group.commands) for (use in command.overview) use], 19)) {
				lines.push(line);
			}
		}
		lines.push("");
		lines.push("`wphx <command> --help` shows the options of a command.");
		return lines.join("\n") + "\n";
	}

	static function page(command:CommandText):String {
		final lines = [
			for (index => use in command.uses)
				(index == 0 ? "Usage: " : "       ") + "wphx " + use
		];
		lines.push("");
		for (line in command.about) {
			lines.push(line);
		}
		if (command.options.length > 0) {
			lines.push("");
			for (line in table(command.options, 0)) {
				lines.push(line);
			}
		}
		return lines.join("\n") + "\n";
	}

	static function table(rows:Array<HelpLine>, least:Int):Array<String> {
		var width = least;
		for (row in rows) {
			width = row.use.length > width ? row.use.length : width;
		}
		return [for (row in rows) "  " + StringTools.rpad(row.use, " ", width) + "  " + row.text];
	}

	/** `--services` of `--services=none`, and `--root` of `--root <id>`. */
	static function optionName(use:String):String {
		return use.split(" ")[0].split("=")[0];
	}

	static function meant(before:String, typed:String, known:Array<String>):Array<String> {
		var nearest:Null<String> = null;
		// Two wrong letters at most, and never a word that shares nothing with the one that was typed.
		var least = typed.length <= 2 ? typed.length : 3;
		for (candidate in known) {
			final found = distance(typed, candidate);
			if (found < least) {
				nearest = candidate;
				least = found;
			}
		}
		return nearest == null ? [] : ["Did you mean `" + before + nearest + "`?"];
	}

	/** How many letters to add, delete or replace to make `right` from `left` (Levenshtein). */
	static function distance(left:String, right:String):Int {
		var row = [for (index in 0...right.length + 1) index];
		for (from in 0...left.length) {
			final next = [from + 1];
			for (to in 0...right.length) {
				final replaced = row[to] + (left.charAt(from) == right.charAt(to) ? 0 : 1);
				final moved = (row[to + 1] < next[to] ? row[to + 1] : next[to]) + 1;
				next.push(replaced < moved ? replaced : moved);
			}
			row = next;
		}
		return row[right.length];
	}
}
