package wordpresshx.cli.project;

import haxe.Exception;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;

/** The Haxe binary that the Lix shim on PATH runs for a project, or why wphx runs `haxe` from PATH instead. */
enum LixHaxeBinaryResult {
	/** The binary that the shim would run. */
	Found(path:String);

	/** The first `haxe` on PATH is not the Lix shim, so wphx runs it as it is. */
	NotShim;

	/**
		The first `haxe` on PATH is a script that starts the Lix shim, as pnpm
		and npm on Windows install it, so wphx cannot tell which binary the shim
		runs and runs the script; the reason names no machine path.
	**/
	Wrapped(reason:String);

	/** The first `haxe` on PATH is the Lix shim, but wphx could not use its binary; the reason names no machine path. */
	NotFound(reason:String);
}

/**
	The Haxe compiler binary that the Lix `haxe` shim runs for a project,
	found the way the shim finds it, so that `wphx dev` can send its
	compile-server requests with the binary itself. The shim is a Node
	program: each call costs about 0.3 s on a busy machine, against about
	0.03 s for the binary.

	The shim (Lix 15.12.4, haxeshim) reads the nearest `.haxerc` at or above
	its working directory, else `<root>/.haxerc`, takes its `version`, and
	runs `<root>/versions/<version>/haxe`, where `<root>` is `HAXE_ROOT`,
	else `HAXESHIM_ROOT`, else `~/haxe` (`%APPDATA%/haxe` on Windows). A
	version that is an absolute path, or starts with `./` or `../`, names the
	installation directory instead. The binary is used only when it reports
	the Haxe version of the project lock, which `wphx doctor` also requires
	of the shim, so both run the same version.

	Only a `haxe` that is a link to `haxeshim.js`, as npm installs Lix on macOS
	and Linux, counts as the shim. A script that starts it (pnpm, and the
	`.cmd` and shell wrappers of npm on Windows) is reported as `Wrapped`, and
	its requests keep starting the shim.
**/
class LixHaxeBinary {
	static inline final WRAPPED = "the `haxe` on PATH is a script that starts the Lix shim (as pnpm and npm on Windows install it), not a link to haxeshim.js, so wphx cannot tell which Haxe binary the shim runs";

	public static function find(context:ProjectContext):LixHaxeBinaryResult {
		try {
			final pathHaxe = firstOnPath("haxe");
			if (pathHaxe == null) {
				return NotShim;
			}
			if (Path.basename(Fs.realpathSync(pathHaxe)) != "haxeshim.js") {
				return startsShim(pathHaxe) ? Wrapped(WRAPPED) : NotShim;
			}
			final expected = lockedVersion(context);
			final root = haxeRoot();
			final config = nearestConfig(context.bootstrap.root, root);
			final version = JsonReader.from(JsonParser.parse(Fs.readFileSync(config).toString("utf8")), ".haxerc", "WPHX2100").string("version", "WPHX2100");
			// The shim takes a relative path against its working directory; wphx starts the server in the project root.
			final installation = if (Path.isAbsolute(version)) {
				version;
			} else if (StringTools.startsWith(version, "./") || StringTools.startsWith(version, "../")) {
				Path.join(context.bootstrap.root, version);
			} else {
				Path.join(root, "versions", version);
			};
			final binary = Path.join(installation, NodeGlobals.process().platform == "win32" ? "haxe.exe" : "haxe");
			// A version that is a path is not repeated: messages name no machine path.
			final named = installation == Path.join(root, "versions", version) ? "the Lix installation of Haxe "
				+ version : "the Haxe installation that .haxerc names";
			if (!Fs.existsSync(binary) || !Fs.statSync(binary).isFile()) {
				return NotFound(named + " has no compiler binary");
			}
			final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(binary, ["-version"], {
				encoding: "utf8",
				timeout: 10000,
				stdio: ["ignore", "pipe", "pipe"]
			});
			final reported = StringTools.trim(Std.string(result.stdout) + Std.string(result.stderr));
			if (result.error != null || result.status != 0) {
				return NotFound("the compiler binary of " + named + " did not run");
			}
			return reported == expected ? Found(binary) : NotFound("the Lix Haxe binary reports " + reported + ", but the project lock requires " + expected);
		} catch (_:Exception) {
			return NotFound("the Lix Haxe binary could not be located from .haxerc and the project lock");
		}
	}

	/** The Haxe version of the project lock (`compiler.haxe`). */
	public static function lockedVersion(context:ProjectContext):String {
		for (component in ProjectContract.array(context.lock, "components", "project lock", "profile-resolution")) {
			if (ProjectContract.string(component, "id", "project lock component", "profile-resolution") == "compiler.haxe") {
				return ProjectContract.string(component, "version", "project lock component", "profile-resolution");
			}
		}
		throw new Exception("the project lock names no compiler.haxe");
	}

	/**
		The first `tool` (such as `haxe`) on PATH, or null; on Windows also
		`<tool>.exe` or `<tool>.cmd`, the files that npm and pnpm write there.
	**/
	public static function firstOnPath(tool:String):Null<String> {
		final nodeProcess = NodeGlobals.process();
		final path = nodeProcess.env.get("PATH");
		final names = nodeProcess.platform == "win32" ? [tool + ".exe", tool + ".cmd", tool] : [tool];
		for (directory in (path == null ? "" : path).split(Path.delimiter)) {
			if (directory.length == 0) {
				continue;
			}
			for (name in names) {
				final candidate = Path.join(directory, name);
				if (Fs.existsSync(candidate)) {
					return candidate;
				}
			}
		}
		return null;
	}

	/** Whether `path` is a small script that names Lix's `haxeshim.js`: the wrapper that pnpm, or npm on Windows, writes for the shim. */
	static function startsShim(path:String):Bool {
		final stat = Fs.statSync(path);
		return stat.isFile() && stat.size <= 65536 && Fs.readFileSync(path).toString("utf8").indexOf("haxeshim") >= 0;
	}

	/** The Lix root: `HAXE_ROOT`, else `HAXESHIM_ROOT`, else `~/haxe` (`%APPDATA%/haxe` on Windows). */
	public static function haxeRoot():String {
		final nodeProcess = NodeGlobals.process();
		for (name in ["HAXE_ROOT", "HAXESHIM_ROOT"]) {
			final value = nodeProcess.env.get(name);
			if (value != null && value.length > 0) {
				return value;
			}
		}
		final home = nodeProcess.env.get(nodeProcess.platform == "win32" ? "APPDATA" : "HOME");
		if (home == null || home.length == 0) {
			throw new Exception("neither HAXE_ROOT, HAXESHIM_ROOT nor the home directory is set");
		}
		return Path.join(home, "haxe");
	}

	/**
		The Haxe version that the Lix shim runs in `directory`: the `version`
		of the `.haxerc` it reads there (`nearestConfig`), or null when that
		cannot be read. The SDK's markup and editor compiles run the shim in
		its packages/hxx and packages/gutenberg.
	**/
	public static function configuredVersion(directory:String):Null<String> {
		try {
			final config = nearestConfig(directory, haxeRoot());
			return JsonReader.from(JsonParser.parse(Fs.readFileSync(config).toString("utf8")), ".haxerc", "WPHX2100").string("version", "WPHX2100");
		} catch (_:Exception) {
			return null;
		}
	}

	/** The `.haxerc` that the Lix shim reads when it runs in `start`: the nearest one at or above it, else `<root>/.haxerc`. */
	public static function nearestConfig(start:String, root:String):String {
		var directory = Path.resolve(start);
		while (true) {
			final candidate = Path.join(directory, ".haxerc");
			if (Fs.existsSync(candidate)) {
				return candidate;
			}
			final parent = Path.dirname(directory);
			if (parent == directory) {
				return Path.join(root, ".haxerc");
			}
			directory = parent;
		}
	}
}
