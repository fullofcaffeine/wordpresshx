package wordpresshx.cli.project.development;

import haxe.DynamicAccess;
import haxe.Exception;
import haxe.Timer;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.Crypto;
import js.node.Fs;
import js.node.Path;
import js.node.child_process.ChildProcess as NodeChildProcess;
import js.node.child_process.ChildProcess.ChildProcessEvent;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.CanonicalJson;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.closedjson.JsonValue.JsonField;
import wordpresshx.cli.project.CompileServerSession;
import wordpresshx.cli.project.development.DevelopmentPlan.DevelopmentService;
import wordpresshx.cli.project.development.DevelopmentProcessLaunch.DevelopmentProcessOwnership;
import wordpresshx.cli.project.development.DevelopmentProcessLaunch.WordPressAdminLogin;

/** SDK-owned WordPress 7.0/MariaDB development process derived from Haxe intent. */
class WordPressProvider {
	static inline final WORDPRESS_IMAGE = "docker.io/library/wordpress@sha256:9a37e25aa7cb8b01a7a6c9ff0af7b9c0aca1ff78b489dd3756f90142a58d3161";
	static inline final DATABASE_IMAGE = "docker.io/library/mariadb@sha256:49117dcc565cf51aa57ac5fca59ab31213402ff0eae6ffc13c46a37b938f7e4b";
	static inline final INTERNAL_PASSWORD = "WPHX_INTERNAL_WORDPRESS_DB_PASSWORD";
	static inline final INTERNAL_ROOT_PASSWORD = "WPHX_INTERNAL_WORDPRESS_DB_ROOT_PASSWORD";
	static inline final INTERNAL_RELOAD_CLIENT = "WPHX_INTERNAL_WORDPRESS_RELOAD_CLIENT";
	static inline final INTERNAL_RELOAD_EVENTS = "WPHX_INTERNAL_WORDPRESS_RELOAD_EVENTS";
	static inline final INTERNAL_ADMIN_PASSWORD = "WPHX_INTERNAL_WORDPRESS_ADMIN_PASSWORD";
	static inline final INTERNAL_PLUGIN_ENTRY = "WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY";
	static inline final INTERNAL_SITE_TITLE = "WPHX_INTERNAL_WORDPRESS_SITE_TITLE";
	static inline final INTERNAL_SITE_URL = "WPHX_INTERNAL_WORDPRESS_SITE_URL";
	static inline final CONTAINER_READABLE_DIRECTORY_MODE = 493;
	static inline final CONTAINER_READABLE_FILE_MODE = 420;
	static inline final PRIVATE_FILE_MODE = 384;
	static inline final CLEANUP_TIMEOUT_MS = 10000;
	static final EXECUTOR_ENVIRONMENT = [
		"DOCKER_CERT_PATH",
		"DOCKER_CONFIG",
		"DOCKER_CONTEXT",
		"DOCKER_HOST",
		"DOCKER_TLS_VERIFY",
		"HOME",
		"USERPROFILE"
	];

	/**
		`fresh` (from `wphx dev --fresh`) deletes the kept site of a plugin
		before it starts. A site that wphx does not install, declared with
		`Dev.wordpress()`, starts empty and is deleted on every stop.
	**/
	public static function launch(project:DevelopmentProject, service:DevelopmentService, port:Int, workingDirectory:String,
			environment:DynamicAccess<String>, reload:Null<WordPressReloadAdapter>, fresh:Bool):DevelopmentProcessLaunch {
		if (project.profileId != "wp70-release") {
			return invalid("the built-in WordPress provider has no exact image mapping for profile " + project.profileId);
		}
		for (name in service.environment) {
			if (reservedEnvironment(name)) {
				return invalid("runtime environment name " + name + " is reserved by the built-in WordPress provider");
			}
		}

		final configuredPassword = environment.get("WP_DB_PASSWORD");
		environment.remove("WP_DB_PASSWORD");
		if (reload == null) {
			return invalid("requires its derived browser reload adapter");
		}
		environment.set(INTERNAL_RELOAD_CLIENT, reload.clientUrl);
		environment.set(INTERNAL_RELOAD_EVENTS, reload.eventsUrl);
		final hostEnvironment = NodeGlobals.process().env;
		for (name in EXECUTOR_ENVIRONMENT) {
			final value = hostEnvironment.get(name);
			if (value != null) {
				environment.set(name, value);
			}
		}
		final runtimeDirectory = Path.join(project.root, ".wphx/runtime");
		final deployablePlugin = project.deployablePlugin;
		var adminLogin:Null<WordPressAdminLogin> = null;
		var site:Null<WordPressSite> = null;
		final projectName = if (deployablePlugin != null) {
			final kept = WordPressSite.open(project, service, runtimeDirectory, environment, fresh, port);
			site = kept;
			environment.set(INTERNAL_PASSWORD, kept.databasePassword);
			environment.set(INTERNAL_ROOT_PASSWORD, kept.databaseRootPassword);
			// The site keeps its password until --fresh; wphx dev prints it.
			adminLogin = {user: WordPressBootstrapAdapter.ADMIN_USER, password: kept.adminPassword};
			environment.set(INTERNAL_ADMIN_PASSWORD, kept.adminPassword);
			environment.set(INTERNAL_PLUGIN_ENTRY, deployablePlugin.entry);
			environment.set(INTERNAL_SITE_TITLE, project.projectId);
			environment.set(INTERNAL_SITE_URL, "http://127.0.0.1:" + Std.string(port));
			kept.name;
		} else {environment.set(INTERNAL_PASSWORD, configuredPassword == null
			|| configuredPassword.length == 0 ? randomPassword() : configuredPassword);
			environment.set(INTERNAL_ROOT_PASSWORD, randomPassword());
			"wphx-"
			+ project.toolchainSha256.substr(0, 12)
			+ "-"
			+ Std.string(NodeGlobals.process().pid)
			+ "-"
			+ safeName(service.id).substr(0, 24);
		};
		final composePath = Path.join(runtimeDirectory, projectName + ".compose.json");
		final pluginDirectory = Path.join(runtimeDirectory, projectName + ".mu-plugins");
		final pluginPath = Path.join(pluginDirectory, "wordpresshx-dev-reload.php");
		final bootstrapPath = Path.join(runtimeDirectory, projectName + ".bootstrap.php");
		// The copies of the published plugin folder that the site runs (PluginGenerations).
		final generationsDirectory = Path.join(runtimeDirectory, projectName + ".plugin");
		var generations:Null<PluginGenerations> = null;
		var copyFailure:Null<String> = null;
		try {
			if (site != null) {
				// Files that a wphx dev which ended without stopping left; this one holds the site's lock.
				removeRuntimeFiles(composePath, pluginPath, bootstrapPath, pluginDirectory, generationsDirectory);
			}
			Fs.mkdirSync(pluginDirectory, CONTAINER_READABLE_DIRECTORY_MODE);
			Fs.writeFileSync(pluginPath, WordPressReloadAdapter.pluginSource(), {
				encoding: "utf8",
				mode: CONTAINER_READABLE_FILE_MODE,
				flag: "wx"
			});
			if (deployablePlugin != null) {
				Fs.writeFileSync(bootstrapPath, WordPressBootstrapAdapter.source(), {
					encoding: "utf8",
					mode: PRIVATE_FILE_MODE,
					flag: "wx"
				});
				try {
					final created = new PluginGenerations(generationsDirectory);
					created.deploy(project.root, deployablePlugin.relativeDirectory, deployablePlugin.sourceMapDirectory);
					generations = created;
				} catch (failure:CliFailure) {
					copyFailure = failure.message;
					throw failure;
				} catch (failure:Exception) {
					copyFailure = PluginGenerations.cause(failure);
					throw failure;
				}
			}
			Fs.writeFileSync(composePath,
				CanonicalJson.encode(compose(project, service, port, environment, pluginDirectory, bootstrapPath, generationsDirectory)) + "\n", {
					encoding: "utf8",
					mode: PRIVATE_FILE_MODE,
					flag: "wx"
				});
		} catch (_:Exception) {
			removeRuntimeFiles(composePath, pluginPath, bootstrapPath, pluginDirectory, generationsDirectory);
			if (site != null) {
				site.release();
			}
			final copyCause = copyFailure;
			if (copyCause != null) {
				throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider could not copy the published plugin for the site: " + copyCause, 7,
					"service-start", null, [
						"Free disk space or fix the permissions of .wphx/runtime and build/, then start wphx dev again."
					]);
			}
			return invalid("could not create its private generated Compose configuration");
		}
		final live = generations;

		final commonArguments = [
			"compose",
			"--ansi",
			"never",
			"--project-name",
			projectName,
			"--file",
			composePath
		];
		final left = site != null ? "the containers of the development WordPress site (Docker Compose project "
			+ projectName
			+ "), which the next wphx dev in this project replaces; to stop them now: docker compose --project-name "
			+ projectName
			+ " stop" : "the containers and volumes of the development WordPress site (Docker Compose project "
			+ projectName
			+ "); to remove them: docker compose --project-name "
			+ projectName
			+ " down --volumes";
		return {
			executable: "docker",
			arguments: commonArguments.concat(["up", "--abort-on-container-exit", "--force-recreate", "--remove-orphans"]),
			workingDirectory: workingDirectory,
			environment: environment,
			ownership: DirectChild,
			cleanup: done -> cleanup(commonArguments, workingDirectory, environment, composePath, pluginPath, bootstrapPath, pluginDirectory,
				generationsDirectory, site, done),
			leftWithoutCleanup: left,
			adminLogin: adminLogin,
			publishPlugin: live == null
			|| deployablePlugin == null ? null : current -> publishPlugin(live, deployablePlugin.entry, current)};
	}

	/**
		Copy the plugin folder that the current build published to the site
		(PluginGenerations), before the browser reloads. A failure leaves the
		site on its previous copy.
	**/
	static function publishPlugin(generations:PluginGenerations, entry:String, project:DevelopmentProject):Void {
		final plugin = project.deployablePlugin;
		if (plugin == null) {
			throw PluginGenerations.failure("the project no longer declares the plugin that the site runs");
		}
		if (plugin.entry != entry) {
			// The site links and activates the folder and main file it started with.
			throw PluginGenerations.failure("the plugin's folder or main file changed from the ones the site started with; stop wphx dev and start it again");
		}
		try {
			generations.deploy(project.root, plugin.relativeDirectory, plugin.sourceMapDirectory);
		} catch (failure:CliFailure) {
			throw PluginGenerations.failure(failure.message);
		} catch (failure:Exception) {
			throw PluginGenerations.failure(PluginGenerations.cause(failure));
		}
	}

	static function compose(project:DevelopmentProject, service:DevelopmentService, port:Int, environment:DynamicAccess<String>, reloadDirectory:String,
			bootstrapPath:String, generationsDirectory:String):JsonValue {
		if (project.deployablePlugin != null) {
			return pluginCompose(project, service, port, reloadDirectory, bootstrapPath, generationsDirectory);
		}
		final wordpressEnvironment:Array<JsonField> = [
			field("WORDPRESS_DB_HOST", text("database:3306")),
			field("WORDPRESS_DB_NAME", text("wordpresshx")),
			field("WORDPRESS_DB_PASSWORD", interpolation(INTERNAL_PASSWORD)),
			field("WORDPRESS_DB_USER", text("wordpresshx")),
			field("WORDPRESS_DEBUG", text("1")),
			field("WPHX_DEV_RELOAD_CLIENT", interpolation(INTERNAL_RELOAD_CLIENT)),
			field("WPHX_DEV_RELOAD_EVENTS", interpolation(INTERNAL_RELOAD_EVENTS))
		];
		for (name in service.environment) {
			if (environment.get(name) != null) {
				wordpressEnvironment.push(field(name, interpolation(name)));
			}
		}
		final labels = object([
			field("dev.wordpresshx.owned", text("true")),
			field("dev.wordpresshx.profile", text(project.profileId)),
			field("dev.wordpresshx.project", text(project.projectId)),
			field("dev.wordpresshx.service", text(service.id))
		]);
		return object([
			field("services", object([
				field("database", object([
					field("environment", object([
						field("MARIADB_DATABASE", text("wordpresshx")),
						field("MARIADB_PASSWORD", interpolation(INTERNAL_PASSWORD)),
						field("MARIADB_ROOT_PASSWORD", interpolation(INTERNAL_ROOT_PASSWORD)),
						field("MARIADB_USER", text("wordpresshx"))
					])),
					field("healthcheck", object([
						field("interval", text("1s")),
						field("retries", number(60)),
						field("start_period", text("2s")),
						field("test",
							array([
								text("CMD"),
								text("healthcheck.sh"),
								text("--connect"),
								text("--innodb_initialized")
							])),
						field("timeout", text("2s"))
					])),
					field("image", text(DATABASE_IMAGE)),
					field("labels", labels),
					field("stop_grace_period", text("3s"))
				])),
				field("wordpress", object([
					field("depends_on", object([field("database", object([field("condition", text("service_healthy"))]))])),
					field("environment", object(wordpressEnvironment)),
					field("image", text(WORDPRESS_IMAGE)),
					field("labels", labels),
					field("ports", array([text("127.0.0.1:" + Std.string(port) + ":80")])),
					field("stop_grace_period", text("3s")),
					field("volumes", array([
						object([
							field("read_only", BoolValue(true)),
							field("source", text(reloadDirectory)),
							field("target", text("/var/www/html/wp-content/mu-plugins")),
							field("type", text("bind"))
						])
					]))
				]))
			]))
		]);
	}

	static function pluginCompose(project:DevelopmentProject, service:DevelopmentService, port:Int, reloadDirectory:String, bootstrapPath:String,
			generationsDirectory:String):JsonValue {
		final plugin = project.deployablePlugin;
		if (plugin == null) {
			return invalid("lost its compiler-derived plugin before composing the development provider");
		}
		final labels = object([
			field("dev.wordpresshx.owned", text("true")),
			field("dev.wordpresshx.profile", text(project.profileId)),
			field("dev.wordpresshx.project", text(project.projectId)),
			field("dev.wordpresshx.service", text(service.id))
		]);
		final databaseEnvironment = object([
			field("MARIADB_DATABASE", text("wordpresshx")),
			field("MARIADB_PASSWORD", interpolation(INTERNAL_PASSWORD)),
			field("MARIADB_ROOT_PASSWORD", interpolation(INTERNAL_ROOT_PASSWORD)),
			field("MARIADB_USER", text("wordpresshx"))
		]);
		final wordpressEnvironment = object([
			field("WORDPRESS_DB_HOST", text("database:3306")),
			field("WORDPRESS_DB_NAME", text("wordpresshx")),
			field("WORDPRESS_DB_PASSWORD", interpolation(INTERNAL_PASSWORD)),
			field("WORDPRESS_DB_USER", text("wordpresshx")),
			field("WORDPRESS_DEBUG", text("1")),
			field("WPHX_DEV_PLUGIN_ENTRY", interpolation(INTERNAL_PLUGIN_ENTRY)),
			field("WPHX_DEV_RELOAD_CLIENT", interpolation(INTERNAL_RELOAD_CLIENT)),
			field("WPHX_DEV_RELOAD_EVENTS", interpolation(INTERNAL_RELOAD_EVENTS))
		]);
		final bootstrapEnvironment = object([
			field("WORDPRESS_DB_HOST", text("database:3306")),
			field("WORDPRESS_DB_NAME", text("wordpresshx")),
			field("WORDPRESS_DB_PASSWORD", interpolation(INTERNAL_PASSWORD)),
			field("WORDPRESS_DB_USER", text("wordpresshx")),
			// The reload mu-plugin links the plugin folder also while the installer loads WordPress.
			field("WPHX_DEV_PLUGIN_ENTRY", interpolation(INTERNAL_PLUGIN_ENTRY)),
			field("WPHX_INTERNAL_WORDPRESS_ADMIN_PASSWORD", interpolation(INTERNAL_ADMIN_PASSWORD)),
			field("WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY", interpolation(INTERNAL_PLUGIN_ENTRY)),
			field("WPHX_INTERNAL_WORDPRESS_SITE_TITLE", interpolation(INTERNAL_SITE_TITLE)),
			field("WPHX_INTERNAL_WORDPRESS_SITE_URL", interpolation(INTERNAL_SITE_URL))
		]);
		// The site's volumes, which a stop keeps: the WordPress files, named
		// after the image so that a new image gets its own copy; wp-content,
		// with uploads and anything installed in wp-admin; and the database.
		final coreVolume = "wordpress-" + WORDPRESS_IMAGE.substr(WORDPRESS_IMAGE.indexOf("@sha256:") + "@sha256:".length, 12);
		final wordpressData = object([
			field("source", text(coreVolume)),
			field("target", text("/var/www/html")),
			field("type", text("volume"))
		]);
		final contentData = object([
			field("source", text("wp-content")),
			field("target", text("/var/www/html/wp-content")),
			field("type", text("volume"))
		]);
		final databaseData = object([
			field("source", text("database")),
			field("target", text("/var/lib/mysql")),
			field("type", text("volume"))
		]);
		final reloadVolume = object([
			field("read_only", BoolValue(true)),
			field("source", text(reloadDirectory)),
			field("target", text("/var/www/html/wp-content/mu-plugins")),
			field("type", text("bind"))
		]);
		// The copies of the published plugin folder; the reload mu-plugin links wp-content/plugins/<slug> to the live one.
		final pluginVolume = object([
			field("read_only", BoolValue(true)),
			field("source", text(generationsDirectory)),
			field("target", text(PluginGenerations.CONTAINER_ROOT)),
			field("type", text("bind"))
		]);
		final bootstrapVolume = object([
			field("read_only", BoolValue(true)),
			field("source", text(bootstrapPath)),
			field("target", text("/opt/wordpresshx/dev-bootstrap.php")),
			field("type", text("bind"))
		]);
		final wordpressHealthcheck = object([
			field("interval", text("1s")),
			field("retries", number(120)),
			field("start_period", text("1s")),
			field("test", array([
				text("CMD"),
				text("php"),
				text("-r"),
				text("exit("
					+ WordPressBootstrapAdapter.siteComplete(WordPressBootstrapAdapter.livePluginFile("'" + Path.basename(plugin.entry) + "'"))
					+ " ? 0 : 1);")
			])),
			field("timeout", text("2s"))
		]);
		return object([
			field("networks", object([field("default", object([field("labels", labels)]))])),
			field("services", object([
				field("bootstrap", object([
					field("command", array([text("/opt/wordpresshx/dev-bootstrap.php")])),
					field("depends_on",
						object([
							field("database", object([field("condition", text("service_healthy"))])),
							field("wordpress", object([field("condition", text("service_healthy"))]))
						])),
					field("entrypoint", array([text("php")])),
					field("environment", bootstrapEnvironment),
					field("image", text(WORDPRESS_IMAGE)),
					field("labels", labels),
					field("stop_grace_period", text("1s")),
					field("volumes", array([wordpressData, contentData, reloadVolume, pluginVolume, bootstrapVolume]))
				])),
				field("database", object([
					field("environment", databaseEnvironment),
					field("healthcheck",
						object([
							field("interval", text("1s")),
							field("retries", number(120)),
							field("start_period", text("2s")),
							field("test",
								array([
									text("CMD"),
									text("healthcheck.sh"),
									text("--connect"),
									text("--innodb_initialized")
								])),
							field("timeout", text("2s"))
						])),
					field("image", text(DATABASE_IMAGE)),
					field("labels", labels),
					field("stop_grace_period", text("3s")),
					field("volumes", array([databaseData]))
				])),
				field("wordpress", object([
					field("depends_on", object([field("database", object([field("condition", text("service_healthy"))]))])),
					field("environment", wordpressEnvironment),
					field("healthcheck", wordpressHealthcheck),
					field("image", text(WORDPRESS_IMAGE)),
					field("labels", labels),
					field("ports", array([text("127.0.0.1:" + Std.string(port) + ":80")])),
					field("stop_grace_period", text("3s")),
					field("volumes", array([wordpressData, contentData, reloadVolume, pluginVolume]))
				]))
			])),
			field("volumes", object([
				field("database", object([field("labels", labels)])),
				field("wp-content", object([field("labels", labels)])),
				field(coreVolume, object([field("labels", labels)]))
			]))
		]);
	}

	/** Stops the site's containers; a kept site keeps its volumes and gives up its lock. **/
	static function cleanup(commonArguments:Array<String>, workingDirectory:String, environment:DynamicAccess<String>, composePath:String, pluginPath:String,
			bootstrapPath:String, pluginDirectory:String, generationsDirectory:String, site:Null<WordPressSite>, done:Void->Void):Void {
		var child:Null<NodeChildProcess> = null;
		var timer:Null<Timer> = null;
		var settled = false;
		final complete = () -> {
			if (settled) {
				return;
			}
			settled = true;
			if (timer != null) {
				timer.stop();
			}
			removeRuntimeFiles(composePath, pluginPath, bootstrapPath, pluginDirectory, generationsDirectory);
			if (site != null) {
				site.release();
			}
			done();
		};
		try {
			final down = ["down", "--remove-orphans", "--timeout", "3"].concat(site == null ? ["--volumes"] : []);
			child = ChildProcess.spawn("docker", commonArguments.concat(down), {
				cwd: workingDirectory,
				env: environment,
				shell: false,
				stdio: ["ignore", "ignore", "ignore"]
			});
			child.once(ChildProcessEvent.Error, (_:Error) -> complete());
			child.once(ChildProcessEvent.Exit, (_:Int, _:String) -> complete());
			timer = Timer.delay(() -> {
				if (child != null) {
					child.kill("SIGKILL");
				}
				complete();
			}, CLEANUP_TIMEOUT_MS);
		} catch (_:Exception) {
			complete();
		}
	}

	static function removeRuntimeFiles(composePath:String, pluginPath:String, bootstrapPath:String, pluginDirectory:String, generationsDirectory:String):Void {
		try {
			if (Fs.existsSync(composePath)) {
				Fs.unlinkSync(composePath);
			}
		} catch (_:Exception) {}
		try {
			if (Fs.existsSync(bootstrapPath)) {
				Fs.unlinkSync(bootstrapPath);
			}
		} catch (_:Exception) {}
		try {
			if (Fs.existsSync(pluginPath)) {
				Fs.unlinkSync(pluginPath);
			}
		} catch (_:Exception) {}
		try {
			if (Fs.existsSync(pluginDirectory)) {
				Fs.rmdirSync(pluginDirectory);
			}
		} catch (_:Exception) {}
		try {
			CompileServerSession.removePath(generationsDirectory);
		} catch (_:Exception) {}
	}

	static function randomPassword():String {
		return Crypto.randomBytes(32).toString("hex");
	}

	static function interpolation(name:String):JsonValue {
		return text("${" + name + ":?required}");
	}

	static function reservedEnvironment(name:String):Bool {
		return name == INTERNAL_PASSWORD
			|| name == INTERNAL_ROOT_PASSWORD
			|| name == INTERNAL_RELOAD_CLIENT
			|| name == INTERNAL_RELOAD_EVENTS
			|| name == INTERNAL_ADMIN_PASSWORD
			|| name == INTERNAL_PLUGIN_ENTRY
			|| name == INTERNAL_SITE_TITLE
			|| name == INTERNAL_SITE_URL
			|| StringTools.startsWith(name, "WORDPRESS_")
			|| StringTools.startsWith(name, "MARIADB_")
			|| StringTools.startsWith(name, "DOCKER_")
			|| StringTools.startsWith(name, "COMPOSE_");
	}

	/** `value` with every character other than a-z and 0-9 replaced by `-`, for Compose project names. **/
	public static function safeName(value:String):String {
		final result = new StringBuf();
		for (index in 0...value.length) {
			final character = value.charAt(index);
			result.add(~/[a-z0-9]/.match(character) ? character : "-");
		}
		return result.toString();
	}

	static function object(fields:Array<JsonField>):JsonValue {
		return ObjectValue(fields);
	}

	static function array(values:Array<JsonValue>):JsonValue {
		return ArrayValue(values);
	}

	static function text(value:String):JsonValue {
		return StringValue(value);
	}

	static function number(value:Int):JsonValue {
		return NumberValue(Std.string(value));
	}

	static function field(name:String, value:JsonValue):JsonField {
		return {name: name, value: value};
	}

	static function invalid<T>(message:String):T {
		throw new CliFailure("WPHX2330", "SDK-owned WordPress development provider " + message, 7, "service-start", null, [
			"Use the exact wp70-release provider with a working Docker Compose v2 installation, or run with --services=none."
		]);
	}
}
