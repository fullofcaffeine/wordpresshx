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
import wordpresshx.cli.project.ProcessLiveness;
import wordpresshx.cli.project.ProjectContract;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.project.development.DevelopmentPlan.DevelopmentService;

/** What `.wphx/runtime/<site>.site.json` stores. **/
private typedef StoredSite = {
	final adminPassword:String;
	final databasePassword:String;
	final databaseRootPassword:String;
	final port:Int;
}

/**
	The WordPress site that `wphx dev` installs for a plugin, kept from one run
	to the next.

	Its content lives in Docker volumes of one Compose project, named after
	the project and its directory, and a stop keeps them. Its passwords and
	last port live in `.wphx/runtime/<name>.site.json` (mode 0600): MariaDB
	keeps the passwords it was first started with, and WordPress names its
	login cookie after the site address. `wphx dev --fresh` deletes the site
	first, so it starts empty with new passwords. When the file is missing or
	unreadable and the site's volumes exist, wphx stops instead of deleting
	them. A lock file holds the process ID of the `wphx dev` that runs the
	site, so a second one in the same project stops with an error instead of
	taking over the first one's containers.
**/
class WordPressSite {
	static inline final SCHEMA = "wordpress-hx.dev-site.v1";
	static inline final PRIVATE_FILE_MODE = 384;
	static inline final DOCKER_TIMEOUT_MS = 120000;
	static final SECRET = ~/^[0-9a-f]{64}$/;

	/** The Compose project name; the volume names start with it. **/
	public final name:String;

	public final adminPassword:String;
	public final databasePassword:String;
	public final databaseRootPassword:String;

	final lockPath:String;

	/**
		Takes the site's lock, deletes the site first when `fresh` is set,
		records `port` as the site's port, and returns the site with its
		passwords. `environment` is the environment of the `docker` commands.
		Throws a `CliFailure` when another live `wphx dev` runs the site, when
		the passwords of existing volumes are lost, or when Docker fails.
	**/
	public static function open(project:DevelopmentProject, service:DevelopmentService, runtimeDirectory:String, environment:DynamicAccess<String>,
			fresh:Bool, port:Int):WordPressSite {
		final name = siteName(project, service);
		final lockPath = Path.join(runtimeDirectory, name + ".lock");
		lock(lockPath);
		try {
			final sitePath = Path.join(runtimeDirectory, name + ".site.json");
			final stored = fresh ? null : readSite(sitePath);
			if (fresh) {
				reset(name, runtimeDirectory, environment);
			} else if (stored == null && volumesExist(name, runtimeDirectory, environment)) {
				throw new CliFailure("WPHX2334",
					"the development WordPress site of this project has Docker volumes, but its passwords in .wphx/runtime/" + name +
					".site.json are missing or unreadable",
					7, "service-start", null, [
						"Restore that file to keep the site, or run wphx dev --fresh to delete the site and install a new one."
					]);
			}
			final site:StoredSite = stored == null ? {
				adminPassword: randomSecret(),
				databasePassword: randomSecret(),
				databaseRootPassword: randomSecret(),
				port: port
			} : {
				adminPassword: stored.adminPassword,
				databasePassword: stored.databasePassword,
				databaseRootPassword: stored.databaseRootPassword,
				port: port
				};
			if (stored == null || stored.port != port) {
				writeSite(sitePath, site);
			}
			return new WordPressSite(name, site.adminPassword, site.databasePassword, site.databaseRootPassword, lockPath);
		} catch (error:Exception) {
			unlock(lockPath);
			throw error;
		}
	}

	/** The port the site last used, which wphx dev prefers so that its address, links and login cookie stay the same; null without one. **/
	public static function storedPort(project:DevelopmentProject, service:DevelopmentService):Null<Int> {
		final stored = readSite(Path.join(project.root, ".wphx/runtime", siteName(project, service) + ".site.json"));
		return stored == null ? null : stored.port;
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

	static function siteName(project:DevelopmentProject, service:DevelopmentService):String {
		final rootDigest = OwnershipJson.digest(Buffer.from(project.root, "utf8"));
		return "wphx-"
			+ WordPressProvider.safeName(project.projectId).substr(0, 24)
			+ "-"
			+ rootDigest.substr(0, 12)
			+ "-"
			+ WordPressProvider.safeName(service.id).substr(0, 24);
	}

	static function lock(path:String):Void {
		final pid = NodeGlobals.process().pid;
		for (_ in 0...2) {
			try {
				Fs.writeFileSync(path, Std.string(pid) + "\n", {encoding: "utf8", mode: PRIVATE_FILE_MODE, flag: "wx"});
				return;
			} catch (_:Exception) {} catch (_:Error) {}
			final owner = lockOwner(path);
			if (owner != null && owner != pid && ProcessLiveness.alive(owner)) {
				throw new CliFailure("WPHX2333", "another wphx dev (process " + Std.string(owner) + ") runs the development WordPress site of this project",
					7, "service-start", null, [
						"Stop that wphx dev first, or run this one with --services=none.",
						"If no wphx dev runs in this project, another program now has that process ID: delete .wphx/runtime/" + Path.basename(path) +
						" and start again."
					]);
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

	/** Whether Docker has a volume with the site's Compose project label. **/
	static function volumesExist(name:String, runtimeDirectory:String, environment:DynamicAccess<String>):Bool {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("docker", [
			"volume",
			"ls",
			"--quiet",
			"--filter",
			"label=com.docker.compose.project=" + name
		], {
			cwd: runtimeDirectory,
			encoding: "utf8",
			env: environment,
			shell: false,
			stdio: ["ignore", "pipe", "ignore"],
			timeout: DOCKER_TIMEOUT_MS
		});
		if (result.error != null || result.status != 0) {
			throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not list the Docker volumes of its development site", 7,
				"service-start", null, ["Start Docker with Compose v2, or run with --services=none."]);
		}
		return StringTools.trim(Std.string(result.stdout)).length > 0;
	}

	/**
		Deletes the containers, network and volumes of the Compose project
		`name`. With `--project-name` and no `--file`, Compose finds them by
		their project label; it may also read a Compose file of a parent
		directory, but still removes only resources with that label.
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
			timeout: DOCKER_TIMEOUT_MS
		});
		if (result.error != null || result.status != 0) {
			throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not delete its development site for --fresh", 7, "service-start",
				null, ["Start Docker with Compose v2, or run with --services=none."]);
		}
	}

	/** The stored site, or null when the file is missing or does not hold exactly what writeSite writes. **/
	static function readSite(path:String):Null<StoredSite> {
		final label = "development site passwords";
		try {
			if (!Fs.existsSync(path)) {
				return null;
			}
			final stats = Fs.lstatSync(path);
			if (!stats.isFile() || stats.size > 4096) {
				return null;
			}
			final record = OwnershipJson.parseStrict(Fs.readFileSync(path), label);
			ProjectContract.exactFields(record, ["adminPassword", "databasePassword", "databaseRootPassword", "port", "schema"], label);
			if (ProjectContract.string(record, "schema", label) != SCHEMA) {
				return null;
			}
			final site:StoredSite = {
				adminPassword: ProjectContract.string(record, "adminPassword", label),
				databasePassword: ProjectContract.string(record, "databasePassword", label),
				databaseRootPassword: ProjectContract.string(record, "databaseRootPassword", label),
				port: ProjectContract.integer(record, "port", label)
			};
			if (!SECRET.match(site.adminPassword)
				|| !SECRET.match(site.databasePassword)
				|| !SECRET.match(site.databaseRootPassword)
				|| site.port < 1
				|| site.port > 65535) {
				return null;
			}
			return site;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	static function writeSite(path:String, site:StoredSite):Void {
		final temporary = path + "." + Std.string(NodeGlobals.process().pid) + ".tmp";
		try {
			if (Fs.existsSync(temporary)) {
				Fs.unlinkSync(temporary);
			}
			Fs.writeFileSync(temporary, OwnershipJson.encodeDocument(OwnershipJson.object([
				"adminPassword" => site.adminPassword,
				"databasePassword" => site.databasePassword,
				"databaseRootPassword" => site.databaseRootPassword,
				"port" => site.port,
				"schema" => SCHEMA
			])), {
				mode: PRIVATE_FILE_MODE,
				flag: "wx"
			});
			Fs.renameSync(temporary, path);
		} catch (_:Exception) {
			unlock(temporary);
			throw storeFailure();
		} catch (_:Error) {
			unlock(temporary);
			throw storeFailure();
		}
	}

	static function storeFailure():CliFailure {
		return new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not store the development site passwords", 7, "service-start", null,
			["Check that .wphx/runtime is a writable directory, then restart wphx dev."]);
	}

	static function randomSecret():String {
		return Crypto.randomBytes(32).toString("hex");
	}
}
