package wordpresshx.cli.project;

import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.WphxVersion;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonParser.JsonParseError;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonReader.JsonReadError;
import wordpresshx.cli.scaffold.ScaffoldProjection;
import wordpresshx.cli.scaffold.ScaffoldToolchain;

private typedef LockedTool = {
	final version:String;
	final identity:String;
}

/** What a lock says that this wphx would not write into it. */
private typedef LockChanges = {
	/** The version of the wphx that wrote it. */
	final writtenBy:String;

	/** One line for each tool that differs. */
	final tools:Array<String>;

	/** Whether wordpress-hx.json has other content now. */
	final configuration:Bool;
}

/**
	The project lock: which wphx, with which compilers and tools, builds the project, and for which wordpress-hx.json.

	Every value in it follows from wordpress-hx.json and this wphx, so a lock is right when it has exactly the bytes that this wphx
	would write. A build, a check and `wphx doctor` refuse another one, and only `wphx lock` writes it: a build must not decide by
	itself that a project moves to other tools.
**/
class ProjectLock {
	static inline final STAGE = "profile-resolution";
	static inline final CODE = "WPHX1019";

	/** The bytes of the project's lock, which are the ones that this wphx writes for it; WPHX1019 when they are not. */
	public static function read(bootstrap:ProjectBootstrap):Buffer {
		final lockBytes = present(bootstrap);
		final expected = content(bootstrap);
		if (lockBytes != null && lockBytes.toString("utf8") == expected) {
			return lockBytes;
		}
		final update = "Run `wphx lock`: it writes the project lock for this wphx and this wordpress-hx.json. Then commit what it changed.";
		if (lockBytes == null) {
			throw failure(bootstrap, "the project lock is missing", [update]);
		}
		final changes = changes(lockBytes, expected);
		if (changes == null) {
			throw failure(bootstrap, "the project lock is damaged", [update]);
		}
		final other = "Or use the wphx that wrote the lock.";
		if (changes.writtenBy != WphxVersion.CURRENT) {
			throw failure(bootstrap,
				'wphx ${changes.writtenBy} wrote the project lock, and this is wphx ${WphxVersion.CURRENT}' + (changes.tools.length == 0 ? "" : ": "
					+ changes.tools.join("; ")),
				[update, other]);
		}
		if (changes.tools.length > 0) {
			throw failure(bootstrap, "the project lock names other tools than this wphx has: " + changes.tools.join("; "), [update, other]);
		}
		throw failure(bootstrap,
			changes.configuration ? "wordpress-hx.json changed after the project lock was written" : "the project lock is not as wphx writes it", [update]);
	}

	/** `wphx lock`: write the lock and the two files that also follow from wordpress-hx.json. What it did, one line for each file. */
	public static function update(bootstrap:ProjectBootstrap):Array<String> {
		final expected = content(bootstrap);
		final before = present(bootstrap);
		final report:Array<String> = [];
		if (write(bootstrap, bootstrap.lockPath, expected)) {
			report.push("Wrote " + bootstrap.lockPath);
			final changed = before == null ? null : changes(before, expected);
			for (tool in (changed == null ? [] : changed.tools)) {
				report.push("  " + tool);
			}
		}
		if (write(bootstrap, ScaffoldProjection.HXML, ScaffoldProjection.expectedHxml(bootstrap))) {
			report.push("Wrote " + ScaffoldProjection.HXML);
		}
		if (write(bootstrap, ScaffoldProjection.HAXERC, ScaffoldProjection.haxerc())) {
			report.push("Wrote " + ScaffoldProjection.HAXERC);
		}
		return report;
	}

	static function present(bootstrap:ProjectBootstrap):Null<Buffer> {
		return ProjectFiles.exists(bootstrap.root, bootstrap.lockPath) ? ProjectFiles.read(bootstrap.root, bootstrap.lockPath, "project lock", STAGE) : null;
	}

	static function content(bootstrap:ProjectBootstrap):String {
		final profile = ProjectContract.fieldObject(bootstrap.config, "profile", "project configuration");
		return ScaffoldToolchain.lock(ProjectContract.string(bootstrap.config, "projectId", "project configuration"),
			ProjectContract.string(profile, "id", "project profile"), bootstrap.config, bootstrap.packageManifestPath, bootstrap.packageLockPath);
	}

	/** What differs from `expected`; null when the lock cannot be read. */
	static function changes(lockBytes:Buffer, expected:String):Null<LockChanges> {
		try {
			final old = JsonReader.from(JsonParser.parse(lockBytes.toString("utf8")), "project lock", CODE);
			final now = JsonReader.from(JsonParser.parse(expected), "project lock", CODE);
			final tools:Array<String> = [];
			final oldTools = components(old);
			final newTools = components(now);
			for (id in newTools.keys()) {
				final tool = newTools[id];
				final before = oldTools[id];
				if (before == null) {
					tools.push('$id ${tool.version} is new');
				} else if (before.version != tool.version) {
					tools.push('$id ${before.version}, now ${tool.version}');
				} else if (before.identity != tool.identity) {
					tools.push('$id ${tool.version}, now from another source');
				}
			}
			tools.sort(ProjectJson.compareText);
			return {
				writtenBy: old.object("generatedBy", CODE).string("cliVersion", CODE),
				tools: tools,
				configuration: configuration(old) != configuration(now)
			};
		} catch (_:JsonParseError) {
			return null;
		} catch (_:JsonReadError) {
			return null;
		}
	}

	static function components(lock:JsonReader):Map<String, LockedTool> {
		final tools:Map<String, LockedTool> = [];
		for (value in lock.array("components", CODE)) {
			final component = JsonReader.from(value, "project lock component", CODE);
			tools.set(component.string("id", CODE), {version: component.string("version", CODE), identity: component.string("identity", CODE)});
		}
		return tools;
	}

	static function configuration(lock:JsonReader):String {
		return lock.object("project", CODE).string("configSemanticSha256", CODE);
	}

	/** Whether the file had other content; a reader never sees a half-written one. */
	static function write(bootstrap:ProjectBootstrap, path:String, text:String):Bool {
		final target = Path.join(bootstrap.root, path);
		if (ProjectFiles.exists(bootstrap.root, path) && ProjectFiles.read(bootstrap.root, path, path, STAGE).toString("utf8") == text) {
			return false;
		}
		makeFolder(Path.dirname(target));
		final unfinished = target + ".unfinished";
		Fs.writeFileSync(unfinished, text);
		Fs.renameSync(unfinished, target);
		return true;
	}

	/** Git keeps no empty folder, and a checkout may lack one. */
	static function makeFolder(path:String):Void {
		if (!Fs.existsSync(path)) {
			makeFolder(Path.dirname(path));
			Fs.mkdirSync(path);
		}
	}

	static function failure(bootstrap:ProjectBootstrap, message:String, fixes:Array<String>):CliFailure {
		return new CliFailure(CODE, message, 3, STAGE, bootstrap.lockPath, fixes);
	}
}
