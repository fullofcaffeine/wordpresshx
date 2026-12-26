package wordpresshx.cli.setup;

import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.Sha256Digest;
import wordpresshx.cli.project.LixHaxeBinary;
import wordpresshx.cli.project.PluginEditorBuild;
import wordpresshx.cli.project.PluginPhpQuality;

/**
	Where the programs of other projects are that a build runs, and that the
	npm package of wphx does not contain: the bundler of WordPress with its npm
	packages, and the PHP checks with their Composer packages. `wphx setup`
	(SetupCommand) downloads them.

	Each has a folder of its own below the user's cache folder. The folder's
	name has a digest of the files that say which versions belong in it, and of
	the kind of computer, so two wphx versions with the same tools share a
	folder, and one with other tools never runs these. A folder gets its name
	only when it is complete, so the name alone says that the install is
	complete.

	The build script of the repository puts the tools beside the wphx that it
	builds (packages/cli/scripts/build.sh); that wphx runs those.
**/
class InstalledTools {
	static inline final BUNDLER = "packages/gutenberg/build-tooling";

	/** The folders of the SDK in which a build runs `haxe`: each pins its Haxe version and libraries for Lix. */
	public static final HAXE_SCOPES = ["packages/gutenberg", "packages/hxx"];

	/** The files that say which npm packages the bundler has, in the SDK and in the bundler's folder. */
	public static final BUNDLER_FILES = ["package.json", "package-lock.json"];

	/** The folder whose `node_modules` has the bundler, for a build with the SDK in `sdk`. */
	public static function bundler(sdk:String):String {
		final beside = bundlerSource(sdk);
		final folder = Fs.existsSync(Path.join(beside, "node_modules")) ? beside : bundlerFolder(sdk);
		if (!Fs.existsSync(folder)) {
			throw missing();
		}
		return folder;
	}

	/** The SDK's folder with the configuration of the bundler and the files that say which packages it has. */
	public static function bundlerSource(sdk:String):String {
		return Path.join(sdk, BUNDLER);
	}

	/** The folder with the PHP checks. */
	public static function phpChecks():String {
		final folder = phpChecksBeside() ?? phpChecksFolder();
		if (!Fs.existsSync(folder)) {
			throw missing();
		}
		return folder;
	}

	/**
		Fail before a build starts, not at its end, when `wphx setup` has not
		run. A wphx without an SDK, which a test of this repository can make,
		has nothing to set up. It says so itself when a project needs the
		bundler (WPHX3500) or the PHP checks.
	**/
	public static function require():Void {
		if (setupIsDue()) {
			throw missing();
		}
		if (PluginEditorBuild.exposedSdk() != null) {
			phpChecks();
		}
	}

	/**
		Whether this wphx is one from npm on a computer where `wphx setup` has
		not installed Haxe and the bundler. Haxe counts, because Lix downloads
		it, without a word, when something calls `haxe` for the first time. Its
		libraries count, because the next wphx can pin others.
	**/
	public static function setupIsDue():Bool {
		final sdk = PluginEditorBuild.exposedSdk();
		final folder = sdk == null ? null : bundlerToInstall(sdk);
		return sdk != null && folder != null && !(Fs.existsSync(folder) && haxeIsInstalled(sdk));
	}

	/**
		Whether Lix has the Haxe version and every Haxe library of the SDK's
		compiles. `lix download` cannot say so without a network: it asks
		haxe.org for the list of versions on each run.
	**/
	public static function haxeIsInstalled(sdk:String):Bool {
		final environment = NodeGlobals.process().env;
		final root = LixHaxeBinary.haxeRoot();
		final libraries = environment.get("HAXESHIM_LIBCACHE") ?? environment.get("HAXE_LIBCACHE") ?? Path.join(root, "haxe_libraries");
		for (scope in HAXE_SCOPES) {
			final directory = Path.join(sdk, scope);
			final version = LixHaxeBinary.configuredVersion(directory);
			if (version == null || !Fs.existsSync(Path.join(root, "versions", version))) {
				return false;
			}
			for (name in Fs.readdirSync(Path.join(directory, "haxe_libraries"))) {
				// Lix writes this line: `# @install: lix --silent download "<url>" into <folder in its library cache>`.
				final install = ~/^# @install: .+ into (\S+)$/m;
				if (install.match(Fs.readFileSync(Path.join(directory, "haxe_libraries", name)).toString("utf8"))
					&& !Fs.existsSync(Path.join(libraries, install.matched(1)))) {
					return false;
				}
			}
		}
		return true;
	}

	/** Where `wphx setup` puts the bundler, or null when it is beside this wphx. */
	public static function bundlerToInstall(sdk:String):Null<String> {
		return Fs.existsSync(Path.join(bundlerSource(sdk), "node_modules")) ? null : bundlerFolder(sdk);
	}

	/** Where `wphx setup` puts the PHP checks, or null when they are beside this wphx. */
	public static function phpChecksToInstall():Null<String> {
		return phpChecksBeside() == null ? phpChecksFolder() : null;
	}

	static function bundlerFolder(sdk:String):String {
		final digests = [
			for (name in BUNDLER_FILES)
				Sha256Digest.ofBytes(Fs.readFileSync(Path.join(bundlerSource(sdk), name)))
		];
		return folder("bundler", Sha256Digest.ofText(digests.join("\n")));
	}

	static function phpChecksFolder():String {
		return folder("php-checks", PluginPhpQuality.policyDigest(PluginPhpQuality.loadPolicy()));
	}

	/** The PHP checks beside the entry file of this wphx, or null when there are none. */
	static function phpChecksBeside():Null<String> {
		final arguments = NodeGlobals.process().argv;
		if (arguments.length < 2 || !Fs.existsSync(arguments[1])) {
			return null;
		}
		final beside = Path.join(Path.dirname(Fs.realpathSync(Path.resolve(arguments[1]))), "php-quality");
		return Fs.existsSync(beside) ? beside : null;
	}

	static function folder(name:String, sha256:String):String {
		final nodeProcess = NodeGlobals.process();
		final configured = nodeProcess.env.get("XDG_CACHE_HOME");
		final cache = configured != null && Path.isAbsolute(configured) ? configured : Path.join(Os.homedir(), ".cache");
		final digest = Sha256Digest.ofText([sha256, nodeProcess.platform, nodeProcess.arch].join("\n"));
		return Path.join(cache, "wordpress-hx", "tools", name + "-" + digest.substr(0, 16));
	}

	static function missing():CliFailure {
		return new CliFailure("WPHX1201", "the tools that a build runs are not installed: Haxe, the bundler of WordPress or the PHP checks", 7,
			"configuration", null, [
				"Run `wphx setup`. It downloads them once for this computer; a build never downloads anything."
			]);
	}
}
