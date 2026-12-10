package wordpresshx.cli.project.development;

import haxe.DynamicAccess;
import haxe.Exception;
import js.lib.Error;
import js.node.Buffer;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Crypto;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.project.ProjectContract;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.project.development.DevelopmentPlan.DevelopmentService;

/**
	The WordPress site that `wphx dev` installs for a plugin, kept from one run
	to the next.

	Its content lives in Docker volumes of one Compose project, named after
	the project and its directory, and a stop keeps them. Its passwords live in
	`.wphx/runtime/<name>.site.json` (mode 0600), because MariaDB keeps the
	passwords it was first started with. `wphx dev --fresh`, or a missing or
	unreadable password file, deletes the volumes first, so the site starts
	empty with new passwords. A lock file holds the process ID of the
	`wphx dev` that runs the site, so a second one in the same project stops
	with an error instead of taking over the first one's containers.
**/
class WordPressSite {
	static inline final SCHEMA = "wordpress-hx.dev-site.v1";
	static inline final PRIVATE_FILE_MODE = 384;
	static inline final RESET_TIMEOUT_MS = 120000;
	static final SECRET = ~/^[0-9a-f]{64}$/;

	/** The Compose project name; the volume names start with it. **/
	public final name:String;

	public final adminPassword:String;
	public final databasePassword:String;
	public final databaseRootPassword:String;

	final lockPath:String;

	/**
		Takes the site's lock, deletes the site first when `fresh` is set or its
		passwords are unknown, and returns it with its passwords. `environment`
		is the environment of the `docker` commands. Throws a `CliFailure`
		when another live `wphx dev` runs the site or the reset fails.
	**/
	public static function open(project:DevelopmentProject, service:DevelopmentService, runtimeDirectory:String, environment:DynamicAccess<String>,
			fresh:Bool):WordPressSite {
		final rootDigest = OwnershipJson.digest(Buffer.from(project.root, "utf8"));
		final name = "wphx-"
			+ WordPressProvider.safeName(project.projectId).substr(0, 24)
			+ "-"
			+ rootDigest.substr(0, 12)
			+ "-"
			+ WordPressProvider.safeName(service.id).substr(0, 24);
		final lockPath = Path.join(runtimeDirectory, name + ".lock");
		lock(lockPath);
		try {
			final secretsPath = Path.join(runtimeDirectory, name + ".site.json");
			final stored = fresh ? null : readSecrets(secretsPath);
			final secrets = if (stored != null) {
				stored;
			} else {
				reset(name, runtimeDirectory, environment);
				final created = [randomSecret(), randomSecret(), randomSecret()];
				writeSecrets(secretsPath, created);
				created;
			};
			return new WordPressSite(name, secrets[0], secrets[1], secrets[2], lockPath);
		} catch (error:Exception) {
			unlock(lockPath);
			throw error;
		}
	}

	function new(name:String, adminPassword:String, databasePassword:String, databaseRootPassword:String, lockPath:String) {
		this.name = name;
		this.adminPassword = adminPassword;
		this.databasePassword = databasePassword;
		this.databaseRootPassword = databaseRootPassword;
		this.lockPath = lockPath;
	}

	/** Gives up the lock once the site's containers are stopped. **/
	public function release():Void {
		unlock(lockPath);
	}

	static function lock(path:String):Void {
		final pid = NodeGlobals.process().pid;
		for (_ in 0...2) {
			try {
				Fs.writeFileSync(path, Std.string(pid) + "\n", {encoding: "utf8", mode: PRIVATE_FILE_MODE, flag: "wx"});
				return;
			} catch (_:Exception) {} catch (_:Error) {}
			final owner = lockOwner(path);
			if (owner != null && owner != pid && processAlive(owner)) {
				throw new CliFailure("WPHX2333", "another wphx dev (process " + Std.string(owner) + ") runs the development WordPress site of this project",
					7, "service-start", null, ["Stop that wphx dev first, or run this one with --services=none."]);
			}
			// The lock of a wphx dev that ended without stopping its site.
			unlock(path);
		}
		throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not lock its development site", 7, "service-start", null,
			["Check that .wphx/runtime is a writable directory, then restart wphx dev."]);
	}

	static function lockOwner(path:String):Null<Int> {
		try {
			final text = StringTools.trim(Fs.readFileSync(path, {encoding: "utf8"}));
			return ~/^[1-9][0-9]{0,9}$/.match(text) ? Std.parseInt(text) : null;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	static function unlock(path:String):Void {
		try {
			if (Fs.existsSync(path)) {
				Fs.unlinkSync(path);
			}
		} catch (_:Exception) {} catch (_:Error) {}
	}

	static function processAlive(pid:Int):Bool {
		try {
			js.Syntax.code("process.kill({0}, 0)", pid);
			return true;
		} catch (_:Exception) {
			return false;
		}
	}

	/**
		Deletes the containers, network and volumes of the Compose project
		`name`, found by their project label, so no Compose file is needed.
		It runs in the runtime directory, where Compose finds no file of its own.
	**/
	static function reset(name:String, runtimeDirectory:String, environment:DynamicAccess<String>):Void {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("docker", [
			"compose",
			"--ansi",
			"never",
			"--project-name",
			name,
			"down",
			"--volumes",
			"--remove-orphans",
			"--timeout",
			"3"
		], {
			cwd: runtimeDirectory,
			env: environment,
			shell: false,
			stdio: ["ignore", "ignore", "ignore"],
			timeout: RESET_TIMEOUT_MS
		});
		if (result.error != null || result.status != 0) {
			throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not delete the earlier development site", 7, "service-start",
				null, ["Use a working Docker Compose v2 installation, or run with --services=none."]);
		}
	}

	/** The stored [admin, database, database root] passwords, or null when the file is missing or not exactly what writeSecrets writes. **/
	static function readSecrets(path:String):Null<Array<String>> {
		final label = "development site passwords";
		try {
			if (!Fs.existsSync(path)) {
				return null;
			}
			final stats = Fs.lstatSync(path);
			if (!stats.isFile() || stats.size > 4096) {
				return null;
			}
			final record = OwnershipJson.parseCanonical(Fs.readFileSync(path), label);
			ProjectContract.exactFields(record, ["adminPassword", "databasePassword", "databaseRootPassword", "schema"], label);
			if (ProjectContract.string(record, "schema", label) != SCHEMA) {
				return null;
			}
			final secrets = [
				ProjectContract.string(record, "adminPassword", label),
				ProjectContract.string(record, "databasePassword", label),
				ProjectContract.string(record, "databaseRootPassword", label)
			];
			for (secret in secrets) {
				if (!SECRET.match(secret)) {
					return null;
				}
			}
			return secrets;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	static function writeSecrets(path:String, secrets:Array<String>):Void {
		final temporary = path + "." + Std.string(NodeGlobals.process().pid) + ".tmp";
		try {
			if (Fs.existsSync(temporary)) {
				Fs.unlinkSync(temporary);
			}
			Fs.writeFileSync(temporary, OwnershipJson.encodeDocument(OwnershipJson.object([
				"adminPassword" => secrets[0],
				"databasePassword" => secrets[1],
				"databaseRootPassword" => secrets[2],
				"schema" => SCHEMA
			])), {
				mode: PRIVATE_FILE_MODE,
				flag: "wx"
			});
			Fs.renameSync(temporary, path);
		} catch (_:Exception) {
			unlock(temporary);
			throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not store the development site passwords", 7, "service-start",
				null, ["Check that .wphx/runtime is a writable directory, then restart wphx dev."]);
		} catch (_:Error) {
			unlock(temporary);
			throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not store the development site passwords", 7, "service-start",
				null, ["Check that .wphx/runtime is a writable directory, then restart wphx dev."]);
		}
	}

	static function randomSecret():String {
		return Crypto.randomBytes(32).toString("hex");
	}
}
