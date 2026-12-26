package wordpresshx.cli.setup;

import haxe.Exception;
import haxe.Resource;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CommandHelp;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.Sha256Digest;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.project.CompileServerSession;
import wordpresshx.cli.project.PluginEditorBuild;
import wordpresshx.cli.project.PluginPhpQuality;
import wordpresshx.cli.project.ProcessLiveness;
import wordpresshx.cli.project.ProjectTypeScript;

/**
	`wphx setup`: download, once for this computer, what a build runs and the
	npm package of wphx does not contain. No other command of wphx downloads
	a tool (ADR-016).

	- Haxe 4.3.7 and the Haxe libraries, with Lix, into Lix's own folder. Each
	  version has its own place there, so no other Haxe project changes.
	- The bundler of WordPress, with `npm ci`, and the PHP checks, with
	  Composer, into folders of their own (InstalledTools).

	Each part that is there is left as it is, so the command can run again
	after a failure, and on every run of a CI job. An install fills a folder
	with a name of its own, which records the process, and renames it when it
	is complete: one that stops half-way is never used, and two at the same
	time do not disturb each other.
**/
class SetupCommand {
	static inline final STAGE = "setup";
	static inline final LAST_LINES = 20;
	static inline final UNFINISHED = ".unfinished-";

	/** Composer's own folder during an install, in the folder that it fills. */
	static inline final COMPOSER_HOME = "composer-home";

	public static function run(arguments:Array<String>):Void {
		if (arguments.length != 1) {
			throw new CliFailure("WPHX0001", "setup accepts no options", 2, "command", null, CommandHelp.fix("setup"));
		}
		if (NodeGlobals.process().platform == "win32") {
			// npm installs Lix, Haxe and itself there as .cmd files, which Node starts only through a shell (wordpresshx-khj.1.212).
			throw new CliFailure("WPHX1202", "wphx does not build on Windows itself yet", 7, STAGE, null, [
				"Use WSL 2, the Linux inside Windows (https://learn.microsoft.com/windows/wsl/install). Install Node, Lix, PHP 8, curl and wphx there."
			]);
		}
		final sdk = PluginEditorBuild.exposedSdk();
		if (sdk == null) {
			throw new CliFailure("WPHX3500", "this wphx has no browser-sdk directory next to it, so it cannot build an editor or a markup package", 7, STAGE,
				null, [PluginEditorBuild.INSTALL_AGAIN]);
		}
		final bundler = InstalledTools.bundlerToInstall(sdk);
		final phpChecks = InstalledTools.phpChecksToInstall();
		requirePrograms();
		if (!InstalledTools.haxeIsInstalled(sdk)) {
			say("Haxe 4.3.7 and its libraries: downloading what is missing with Lix");
			for (scope in InstalledTools.HAXE_SCOPES) {
				execute("lix", ["--silent", "download"], Path.join(sdk, scope), "Haxe and its libraries");
			}
		}
		say("✓ Haxe 4.3.7 and its libraries");
		install("the bundler of WordPress", "npm packages, about 560 MB on disk", bundler, folder -> {
			for (name in InstalledTools.BUNDLER_FILES) {
				Fs.writeFileSync(Path.join(folder, name), Fs.readFileSync(Path.join(InstalledTools.bundlerSource(sdk), name)));
			}
			execute("npm", [
				"--prefix",
				folder,
				"ci",
				"--omit=dev",
				"--ignore-scripts",
				"--no-audit",
				"--no-fund"
			], folder, "the bundler of WordPress");
		});
		install("the PHP checks", "Composer packages, about 50 MB on disk", phpChecks, installPhpChecks);
		say("wphx is ready. `wphx new plugin <name>` makes a plugin.");
	}

	/** Every program that a download needs, before the first one starts. */
	static function requirePrograms():Void {
		final needs = [
			"lix" => "Lix, which installs Haxe: npm install --global lix@15.12.4",
			"npm" => "npm, which comes with Node",
			"php" => "PHP 8, for the PHP checks",
			"curl" => "curl, which downloads Composer"
		];
		final missing = [
			for (program => need in needs)
				if (ChildProcess.spawnSync(program, ["--version"], {stdio: "ignore"}).error != null) need
		];
		if (missing.length > 0) {
			throw new CliFailure("WPHX1202", "wphx setup needs programs that are not on your PATH: " + [for (need in missing) need.split(",")[0]].join(", "),
				7, STAGE, null, [for (need in missing) "Install " + need]);
		}
	}

	/** Fill `folder` with `fill`, unless it is there, or null: the tools are then beside this wphx. */
	static function install(name:String, what:String, folder:Null<String>, fill:String->Void):Void {
		if (folder == null || Fs.existsSync(folder)) {
			say("✓ " + name + (folder == null ? " (beside this wphx)" : " (" + folder + ")"));
			return;
		}
		say(name + ": downloading " + what);
		final unfinished = folder + UNFINISHED + NodeGlobals.process().pid;
		try {
			ProjectTypeScript.ensureDirectory(Path.dirname(folder));
			removeUnfinished(folder);
			Fs.mkdirSync(unfinished);
			fill(unfinished);
			Fs.renameSync(unfinished, folder);
		} catch (failure:Exception) {
			// The first failure is the one to report, such as a full disk.
			try {
				CompileServerSession.removePath(unfinished);
			} catch (_:Exception) {}
			// Another `wphx setup` may have completed the same folder meanwhile.
			if (!Fs.existsSync(folder)) {
				throw Std.isOfType(failure, CliFailure) ? failure : failed(name, failure.message);
			}
		}
		say("✓ " + name + " (" + folder + ")");
	}

	/** Remove what a `wphx setup` left that was stopped: the process that its folder names has ended, or its number is now this one's, as in a container. */
	static function removeUnfinished(folder:String):Void {
		final prefix = Path.basename(folder) + UNFINISHED;
		for (name in Fs.readdirSync(Path.dirname(folder))) {
			final pid = StringTools.startsWith(name, prefix) ? Std.parseInt(name.substr(prefix.length)) : null;
			if (pid != null && (pid == NodeGlobals.process().pid || !ProcessLiveness.alive(pid))) {
				CompileServerSession.removePath(Path.join(Path.dirname(folder), name));
			}
		}
	}

	static function installPhpChecks(folder:String):Void {
		final what = "the PHP checks";
		for (file in PluginPhpQuality.loadPolicy()) {
			Fs.writeFileSync(Path.join(folder, file.relativePath), file.bytes);
		}
		final toolchain = Resource.getString("wordpresshx-php-quality-toolchain");
		final composer = JsonReader.from(JsonParser.parse(toolchain), "PHP quality toolchain", "WPHX3400").object("composer", "WPHX3400");
		final phar = Path.join(folder, "composer.phar");
		execute("curl", [
			"--fail",
			"--location",
			"--silent",
			"--show-error",
			"--proto",
			"=https",
			"--tlsv1.2",
			composer.string("artifactUrl", "WPHX3400"),
			"--output",
			phar
		], folder, what);
		if (Sha256Digest.ofBytes(Fs.readFileSync(phar)) != composer.string("artifactSha256", "WPHX3400")) {
			throw failed(what, "the downloaded Composer " + composer.string("version", "WPHX3400") + " does not have the expected SHA-256");
		}
		execute("php", [
			phar,
			"install",
			"--working-dir=" + folder,
			"--no-ansi",
			"--no-interaction",
			"--no-progress",
			"--prefer-dist",
			"--optimize-autoloader"
		], folder, what);
		Fs.unlinkSync(phar);
		CompileServerSession.removePath(Path.join(folder, COMPOSER_HOME));
	}

	/** Run one program of an install, and fail with the end of what it printed. */
	static function execute(program:String, arguments:Array<String>, directory:String, what:String):Void {
		final environment = NodeGlobals.process().env.copy();
		// Composer's settings are for the user's own projects: COMPOSER_NO_DEV, for example, would install none of the
		// PHP checks. A login (COMPOSER_AUTH) stays.
		for (name in environment.keys()) {
			if (StringTools.startsWith(name, "COMPOSER") && name != "COMPOSER_AUTH") {
				environment.remove(name);
			}
		}
		environment.set("COMPOSER_HOME", Path.join(directory, COMPOSER_HOME));
		environment.set("COMPOSER_CACHE_DIR", Path.join(directory, COMPOSER_HOME, "cache"));
		// Composer runs no plugin as root without this, and one of the PHP checks' packages is a plugin.
		environment.set("COMPOSER_ALLOW_SUPERUSER", "1");
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(program, arguments, {
			cwd: directory,
			env: environment,
			encoding: "utf8",
			maxBuffer: 64 * 1024 * 1024,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (result.error == null && result.status == 0) {
			return;
		}
		final error:Null<Error> = result.error;
		final printed = StringTools.trim(Std.string(result.stdout) + "\n" + Std.string(result.stderr)).split("\n");
		throw failed(what,
			program
			+ (error != null ? " did not run: " + error.message : result.status == null ? " was stopped by a signal" : " ended with status " + result.status)
			+ "\n"
			+ printed.slice(-LAST_LINES).join("\n"));
	}

	static function failed(what:String, message:String):CliFailure {
		return new CliFailure("WPHX1202", what + " could not be installed: " + message, 7, STAGE, null, [
			"Check the network connection, and behind a proxy the proxy settings of npm, curl, Composer and Lix. Then run `wphx setup` again; it keeps what is already installed."
		]);
	}

	static function say(line:String):Void {
		NodeGlobals.process().stdout.write(line + "\n");
	}
}
