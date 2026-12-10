package wordpresshx.cli.project;

import haxe.Exception;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.NodeGlobals;

/**
	What the `php` on PATH reports about itself, for the key of the PHP
	quality reuse record (PluginPhpQuality): its binary, version, loaded and
	scanned ini files, extensions, and the directories it looks for ini files
	in.

	Asking costs a PHP process, 55-80 ms on a busy machine, and `wphx dev`
	asks for every build. So a process keeps the last answer and asks again
	only when something the answer depends on has changed (see `identity`):
	PATH, `PHPRC`, `PHP_INI_SCAN_DIR`, the binary, the ini files and the ini
	directories, each compared by inode, size, modification and change time.
	An edit that keeps all four is not noticed; `wphx build` and `wphx check`
	ask once per command, so they always see the current PHP.
**/
class PhpRuntimeProbe {
	/** Each value on its own line; the scanned ini files may take several lines, so the fixed values come first and last. */
	static inline final PROBE = 'echo PHP_BINARY, "\\n", PHP_VERSION, "\\n", php_ini_loaded_file(), "\\n", php_ini_scanned_files(), "\\n", implode(",", get_loaded_extensions()), "\\n", PHP_CONFIG_FILE_PATH, "\\n", PHP_CONFIG_FILE_SCAN_DIR, "\\n";';

	/** The last answer of this process, with the `identity` it was given under. */
	static var kept:Null<{identity:String, report:String}> = null;

	/**
		The probe's output, run with the `php` on PATH in `toolRoot` (the
		directory the gate runs in), or null when PHP cannot start, fails or
		writes to stderr; the gate then runs and nothing is stored.
	**/
	public static function report(toolRoot:String):Null<String> {
		final last = kept;
		if (last != null && identity(toolRoot, last.report) == last.identity) {
			return last.report;
		}
		kept = null;
		final php:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("php", ["-r", PROBE], {
			cwd: toolRoot,
			encoding: "utf8",
			timeout: 30000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (php.error != null || php.status != 0 || StringTools.trim(Std.string(php.stderr)).length != 0) {
			return null;
		}
		final report = Std.string(php.stdout);
		final current = identity(toolRoot, report);
		if (current != null) {
			kept = {identity: current, report: report};
		}
		return report;
	}

	/**
		Everything `report` depends on, as of now, or null when the answer may
		not be kept. That is the case when the `php` on PATH is not the binary
		PHP reports (a wrapper or version-manager shim, which can start
		another PHP without changing its own file), or when the report cannot
		be read.
	**/
	static function identity(toolRoot:String, report:String):Null<String> {
		try {
			final lines = report.split("\n");
			// binary, version, loaded ini, scanned ini (one or more lines), extensions, config path, scan directory, "".
			if (lines.length < 8 || lines[lines.length - 1] != "") {
				return null;
			}
			final binary = lines[0];
			final onPath = LixHaxeBinary.firstOnPath("php");
			if (onPath == null || binary.length == 0 || Fs.realpathSync(onPath) != Fs.realpathSync(binary)) {
				return null;
			}
			final environment = NodeGlobals.process().env;
			final variable = (name:String) -> environment.get(name) == null ? "unset" : "=" + environment.get(name);
			final parts = [
				toolRoot,
				variable("PATH"),
				variable("PHPRC"),
				variable("PHP_INI_SCAN_DIR"),
				onPath,
				stamp(Fs.realpathSync(onPath))
			];
			final scanned = [
				for (entry in lines.slice(3, lines.length - 4).join("\n").split(","))
					if (StringTools.trim(entry).length > 0) StringTools.trim(entry)
			];
			final directories = [lines[lines.length - 3], lines[lines.length - 2]];
			final scanVariable = environment.get("PHP_INI_SCAN_DIR");
			if (scanVariable != null) {
				for (entry in scanVariable.split(Path.delimiter)) {
					directories.push(entry);
				}
			}
			final phprc = environment.get("PHPRC");
			if (phprc != null) {
				directories.push(phprc);
			}
			for (file in [lines[2]].concat(scanned)) {
				parts.push(file + " " + stamp(file));
				if (file.length > 0) {
					directories.push(Path.dirname(file));
				}
			}
			for (directory in directories) {
				parts.push(directory + " " + stamp(directory));
			}
			return parts.join("\x00");
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/** Inode, size, modification and change time of `path`, or why there are none. */
	static function stamp(path:String):String {
		if (path.length == 0) {
			return "none";
		}
		try {
			final stats = Fs.statSync(path);
			return [
				Std.string(stats.ino),
				Std.string(stats.size),
				Std.string(stats.mtime.getTime()),
				Std.string(stats.ctime.getTime())
			].join(" ");
		} catch (_:Exception) {
			return "absent";
		} catch (_:Error) {
			return "absent";
		}
	}
}
