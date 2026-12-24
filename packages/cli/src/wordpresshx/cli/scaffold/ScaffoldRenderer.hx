package wordpresshx.cli.scaffold;

import haxe.Resource;
import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.Content;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.scaffold.ScaffoldFile.ScaffoldFileAction;
import wordpresshx.cli.scaffold.ScaffoldFile.ScaffoldOwnership;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldKind;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldMode;
import wordpresshx.cli.project.IdeConfiguration;
import wordpresshx.cli.project.SupportedToolchain;

/** Render the complete minimal site, plugin or theme tree from one validated slug. */
class ScaffoldRenderer {
	/**
		The editor package's prelude: the browser half's block, component, React
		and translation API, and `MetaControl`, which a meta panel's control of
		the plugin's own takes. The React lines import modules, not packages:
		`ReactNode` and `useState` are declared inside `ReactTypes` and `Hooks`.
	**/
	static inline final EDITOR_IMPORTS = "// Imports for every module of the editor package: browser code that Genes compiles to JavaScript.\n"
		+ "// A type imported here wins over a class of the same name in your plugin.\n"
		+ "import wordpress.hx.gutenberg.block.*;\n"
		+ "import wordpress.hx.gutenberg.browser.*;\n"
		+ "import wordpress.hx.gutenberg.components.*;\n"
		+ "import wordpress.hx.gutenberg.editor.MetaControl;\n"
		+ "import wordpress.hx.gutenberg.react.DomTypes;\n"
		+ "import wordpress.hx.gutenberg.react.Hooks;\n"
		+ "import wordpress.hx.gutenberg.react.ReactTypes;\n"
		+ "import wordpresshx.I18n.*;\n";

	/** The markup package's prelude: server HXX's types, translations, and the record types of `wordpresshx.api`. */
	static inline final MARKUP_IMPORTS = "// Imports for every module of the markup package: server HXX that reflaxe.php compiles to PHP.\n"
		+ "// A type imported here wins over a class of the same name in your plugin.\n"
		+ "import wordpress.hx.hxx.*;\n"
		+ "import wordpresshx.I18n.*;\n"
		+ "import wordpresshx.api.*;\n";

	/** Where VS Code reads a project's settings: `wphx init` writes it only when the project has none. */
	static inline final VSCODE_SETTINGS = ".vscode/settings.json";

	public static function plan(request:ScaffoldRequest, cwd:String):ScaffoldPlan {
		final selected = request.projectPath == null ? cwd : request.projectPath;
		final selectedRoot = Path.resolve(selected);
		final projectId = switch request.mode {
			case NewProject:
				switch request.requestedProjectId {
					case null: throw new CliFailure("WPHX3001", "new site requires a project name", 2, "scaffold-plan");
					case value: value;
				}
			case ExistingProject:
				request.requestedProjectId == null ? ScaffoldIdentity.projectId(Path.basename(selectedRoot)) : request.requestedProjectId;
		};
		final targetRoot = switch request.mode {
			case NewProject: Path.join(selectedRoot, projectId);
			case ExistingProject: selectedRoot;
		};
		validateSelectedRoot(request.mode, selectedRoot, targetRoot);
		final packageName = ScaffoldIdentity.packageName(projectId);
		final entryPoint = ScaffoldIdentity.entryPoint(projectId);
		final config = projectConfig(projectId, entryPoint, request.profile);
		final manifest = packageManifest(projectId);
		final packageLock = packageLock(projectId);
		final projectLock = ScaffoldToolchain.lock(projectId, request.profile, config, "package.json", manifest, "package-lock.json", packageLock);
		final files:Array<ScaffoldFile> = [
			gitignore(request.mode, targetRoot),
			new ScaffoldFile(".haxerc", ScaffoldProjection.haxerc(), CliOwned, Create),
			new ScaffoldFile(".wphx/bootstrap/project.hxml", ScaffoldProjection.hxml(entryPoint, ["src"], ["test"]), CliOwned, Create),
			new ScaffoldFile(".wphx/project.lock.json", projectLock, CliOwned, Create),
			new ScaffoldFile("README.md", readme(request.kind, projectId, request.profile), Authored, Create),
			new ScaffoldFile("package.json", manifest, CliOwned, Create),
			new ScaffoldFile("package-lock.json", packageLock, CliOwned, Create),
			new ScaffoldFile("src/" + entryPoint.split(".").join("/") + ".hx", siteSource(request.kind, packageName, projectId, request.profile), Authored,
				Create),
			new ScaffoldFile("test/" + packageName.split(".").join("/") + "/SiteTest.hx", siteTestSource(request.kind, packageName), Authored, Create),
			new ScaffoldFile("wordpress-hx.json", ScaffoldJson.document(config, true), CliOwned, Create)
		];
		if (request.mode == NewProject || !Fs.existsSync(Path.join(targetRoot, VSCODE_SETTINGS))) {
			files.push(new ScaffoldFile(VSCODE_SETTINGS, vscodeSettings(request.kind, packageName), Authored, Create));
		}
		switch request.kind {
			case Plugin:
				// One import.hx per lane: Haxe adds its imports to every module of the package, so the
				// plugin's markup and editor modules start without import lines.
				final packagePath = "src/" + packageName.split(".").join("/");
				files.push(new ScaffoldFile("AGENTS.md", agentInstructions("wordpresshx-agents-plugin", projectId, request.profile), Authored, Create));
				files.push(new ScaffoldFile("assets/.gitkeep", "", Authored, Create));
				files.push(new ScaffoldFile(packagePath + "/editor/import.hx", EDITOR_IMPORTS, Authored, Create));
				files.push(new ScaffoldFile(packagePath + "/markup/import.hx", MARKUP_IMPORTS, Authored, Create));
			case Theme:
				files.push(new ScaffoldFile("AGENTS.md", agentInstructions("wordpresshx-agents-theme", projectId, request.profile), Authored, Create));
				// The stylesheet in the asset root, and the markup package's import.hx and templates.
				for (file in ScaffoldTheme.files(packageName)) {
					files.push(file);
				}
			case Site:
				files.push(new ScaffoldFile("assets/.gitkeep", "", Authored, Create));
		}
		return new ScaffoldPlan(request.mode, request.kind, projectId, ScaffoldIdentity.displayName(projectId), packageName, entryPoint, request.profile,
			targetRoot, projectId, files);
	}

	static function validateSelectedRoot(mode:ScaffoldMode, selectedRoot:String, targetRoot:String):Void {
		if (!Fs.existsSync(selectedRoot)) {
			throw new CliFailure("WPHX3006", "selected scaffold directory does not exist", 5, "scaffold-preflight", null,
				["Create the parent directory explicitly, then rerun the dry-run."]);
		}
		final selectedStats = Fs.lstatSync(selectedRoot);
		if (selectedStats.isSymbolicLink() || !selectedStats.isDirectory()) {
			throw new CliFailure("WPHX3006", "selected scaffold directory must be a real directory", 5, "scaffold-preflight", null,
				["Choose a regular directory rather than a link or special file."]);
		}
		if (mode == ExistingProject) {
			final targetStats = Fs.lstatSync(targetRoot);
			if (targetStats.isSymbolicLink() || !targetStats.isDirectory()) {
				throw new CliFailure("WPHX3006", "init target must be a real directory", 5, "scaffold-preflight");
			}
		}
	}

	static function gitignore(mode:ScaffoldMode, targetRoot:String):ScaffoldFile {
		final relative = ".gitignore";
		if (mode == NewProject || !Fs.existsSync(Path.join(targetRoot, relative))) {
			return new ScaffoldFile(relative, ScaffoldMarker.newDocument(), Authored, Create);
		}
		final absolute = Path.join(targetRoot, relative);
		final stats = Fs.lstatSync(absolute);
		if (stats.isSymbolicLink() || !stats.isFile()) {
			throw new CliFailure("WPHX3006", "existing .gitignore must be a regular non-link file", 5, "scaffold-preflight", relative);
		}
		final bytes = Fs.readFileSync(absolute);
		final source = bytes.toString("utf8");
		if (Buffer.compareBuffers(bytes, Buffer.from(source, "utf8")) != 0) {
			throw new CliFailure("WPHX3005", "existing .gitignore is not valid UTF-8", 5, "scaffold-preflight", relative);
		}
		return new ScaffoldFile(relative, ScaffoldMarker.replace(source), Authored, UpdateMarker(Content.digest(source)));
	}

	static function projectConfig(projectId:String, entryPoint:String, profile:String):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("schema", ScaffoldJson.text("wordpress-hx.project.v1")),
			ScaffoldJson.field("projectId", ScaffoldJson.text(projectId)),
			ScaffoldJson.field("entryPoint", ScaffoldJson.text(entryPoint)),
			ScaffoldJson.field("profile", ScaffoldJson.object([ScaffoldJson.field("id", ScaffoldJson.text(profile))])),
			ScaffoldJson.field("paths", ScaffoldJson.object([
				ScaffoldJson.field("sourceRoots", ScaffoldJson.array([ScaffoldJson.text("src")])),
				ScaffoldJson.field("testRoots", ScaffoldJson.array([ScaffoldJson.text("test")])),
				ScaffoldJson.field("assetRoots", ScaffoldJson.array([ScaffoldJson.text("assets")])),
				ScaffoldJson.field("outputRoots",
					ScaffoldJson.array([
						ScaffoldJson.object([
							ScaffoldJson.field("id", ScaffoldJson.text("wordpress")),
							ScaffoldJson.field("path", ScaffoldJson.text("build/wordpress"))
						])
					])),
				ScaffoldJson.field("distributionRoot", ScaffoldJson.text("dist")),
				ScaffoldJson.field("stateRoot", ScaffoldJson.text(".wphx"))
			])),
			ScaffoldJson.field("toolchain", ScaffoldJson.object([
				ScaffoldJson.field("lock", ScaffoldJson.text(".wphx/project.lock.json")),
				ScaffoldJson.field("packageManager", ScaffoldJson.object([
					ScaffoldJson.field("kind", ScaffoldJson.text("npm")),
					ScaffoldJson.field("manifest", ScaffoldJson.text("package.json")),
					ScaffoldJson.field("lockfile", ScaffoldJson.text("package-lock.json"))
				]))
			])),
			ScaffoldJson.field("environment", ScaffoldJson.object([
				ScaffoldJson.field("build", ScaffoldJson.array([])),
				ScaffoldJson.field("runtime", ScaffoldJson.array([]))
			]))
		]);
	}

	/**
		The VS Code Haxe extension's settings: the editor configuration that
		wphx writes (IdeConfiguration), one Haxe configuration for each
		compile. The extension selects the first configuration whose `files`
		pattern matches the file in the editor, so the editor and markup
		packages come before the server configuration, which matches every
		other Haxe file. Diagnostics run for that file only, because another
		open file may belong to another compile. The completion cache build is
		off: it is a compile that is not a display request, and the editor
		configuration leaves out the block plan files that such a compile of
		a block writes.
	**/
	static function vscodeSettings(kind:ScaffoldKind, packageName:String):String {
		final packagePath = "src/" + packageName.split(".").join("/");
		final configuration = (label:String, hxml:String, files:Null<String>) -> ScaffoldJson.object([
			ScaffoldJson.field("label", ScaffoldJson.text(label)),
			ScaffoldJson.field("args", ScaffoldJson.array([ScaffoldJson.text(hxml)]))
		].concat(files == null ? [] : [ScaffoldJson.field("files", ScaffoldJson.array([ScaffoldJson.text(files)]))]));
		final configurations = switch kind {
			case Plugin: [
					configuration("wphx editor", IdeConfiguration.EDITOR, packagePath + "/editor/**/*.hx"),
					configuration("wphx markup", IdeConfiguration.MARKUP, packagePath + "/markup/**/*.hx"),
					configuration("wphx server", IdeConfiguration.SERVER, "**/*.hx")
				];
			case Theme: [
					configuration("wphx markup", IdeConfiguration.MARKUP, packagePath + "/markup/**/*.hx"),
					configuration("wphx server", IdeConfiguration.SERVER, "**/*.hx")
				];
			case Site: [configuration("wphx server", IdeConfiguration.SERVER, null)];
		};
		return ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("haxe.configurations", ScaffoldJson.array(configurations)),
			ScaffoldJson.field("haxe.diagnosticsForAllOpenFiles", ScaffoldJson.boolean(false)),
			ScaffoldJson.field("haxe.buildCompletionCache", ScaffoldJson.boolean(false))
		]), true);
	}

	static function packageManifest(projectId:String):String {
		return ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("name", ScaffoldJson.text(projectId)),
			ScaffoldJson.field("version", ScaffoldJson.text("0.0.0")),
			ScaffoldJson.field("private", ScaffoldJson.boolean(true)),
			ScaffoldJson.field("scripts",
				ScaffoldJson.object([
					ScaffoldJson.field("build", ScaffoldJson.text("wphx build")),
					ScaffoldJson.field("check", ScaffoldJson.text("wphx check")),
					ScaffoldJson.field("dev", ScaffoldJson.text("wphx dev")),
					ScaffoldJson.field("test", ScaffoldJson.text("wphx test"))
				])),
			ScaffoldJson.field("devDependencies", ScaffoldJson.object([ScaffoldJson.field("@wordpress-hx/cli", ScaffoldJson.text("0.0.0"))])),
			ScaffoldJson.field("engines", ScaffoldJson.object([
				ScaffoldJson.field("node", ScaffoldJson.text(SupportedToolchain.range(SupportedToolchain.NODE)))
			])),
			ScaffoldJson.field("packageManager", ScaffoldJson.text("npm@10.9.2"))
		]), true);
	}

	static function packageLock(projectId:String):String {
		return ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("name", ScaffoldJson.text(projectId)),
			ScaffoldJson.field("version", ScaffoldJson.text("0.0.0")),
			ScaffoldJson.field("lockfileVersion", ScaffoldJson.number(3)),
			ScaffoldJson.field("requires", ScaffoldJson.boolean(true)),
			ScaffoldJson.field("packages", ScaffoldJson.object([
				ScaffoldJson.field("", ScaffoldJson.object([
					ScaffoldJson.field("name", ScaffoldJson.text(projectId)),
					ScaffoldJson.field("version", ScaffoldJson.text("0.0.0")),
					ScaffoldJson.field("devDependencies", ScaffoldJson.object([ScaffoldJson.field("@wordpress-hx/cli", ScaffoldJson.text("0.0.0"))])),
					ScaffoldJson.field("engines", ScaffoldJson.object([
						ScaffoldJson.field("node", ScaffoldJson.text(SupportedToolchain.range(SupportedToolchain.NODE)))
					]))
				])),
				ScaffoldJson.field("node_modules/@wordpress-hx/cli", ScaffoldJson.object([
					ScaffoldJson.field("version", ScaffoldJson.text("0.0.0")),
					ScaffoldJson.field("dev", ScaffoldJson.boolean(true)),
					ScaffoldJson.field("bin", ScaffoldJson.object([ScaffoldJson.field("wphx", ScaffoldJson.text("build/index.js"))])),
					ScaffoldJson.field("engines", ScaffoldJson.object([
						ScaffoldJson.field("node", ScaffoldJson.text(SupportedToolchain.range(SupportedToolchain.NODE)))
					]))
				]))
			]))
		]), true);
	}

	static function siteSource(kind:ScaffoldKind, packageName:String, projectId:String, profile:String):String {
		if (kind == Theme) {
			return ScaffoldTheme.site(packageName);
		}
		if (kind == Plugin) {
			return "package "
				+ packageName
				+ ";\n\n"
				+ "import wordpresshx.WordPress;\n\n"
				+ "/** Haxe-owned plugin authority; identity and native PHP are derived. */\n"
				+ "final class Site {\n"
				+ "\tpublic static final definition = WordPress.plugin();\n"
				+ "}\n";
		}
		return "package "
			+ packageName
			+ ";\n\n"
			+ "/** Haxe-owned site authority; native files are derived build artifacts. */\n"
			+ "final class Site {\n"
			+ '\tpublic static inline final id = "'
			+ projectId
			+ '";\n'
			+ '\tpublic static inline final profile = "'
			+ profile
			+ '";\n\n'
			+ "\tpublic static function main():Void {}\n"
			+ "}\n";
	}

	static function siteTestSource(kind:ScaffoldKind, packageName:String):String {
		if (kind == Theme) {
			return ScaffoldTheme.test(packageName);
		}
		if (kind == Plugin) {
			return "package "
				+ packageName
				+ ";\n\n"
				+ "final class SiteTest {\n"
				+ "\tpublic static function targetIsTyped():Void {\n"
				+ "\t\tfinal target:wordpresshx.WordPress.WordPressTarget = Site.definition.target;\n"
				+ "\t\tif (target != wordpresshx.WordPress.WordPressTarget.Plugin) {\n"
				+ "\t\t\tthrow new haxe.Exception(\"plugin target differs\");\n"
				+ "\t\t}\n"
				+ "\t}\n"
				+ "}\n";
		}
		return "package "
			+ packageName
			+ ";\n\n"
			+ "final class SiteTest {\n"
			+ "\tpublic static function identityIsTyped():Void {\n"
			+ "\t\tfinal identity:String = Site.id;\n"
			+ "\t\tif (identity.length == 0) {\n"
			+ "\t\t\tthrow new haxe.Exception(\"site identity is empty\");\n"
			+ "\t\t}\n"
			+ "\t}\n"
			+ "}\n";
	}

	/**
		A new project's AGENTS.md: the text of `packages/cli/assets/scaffold-agents-<kind>.md`,
		which wphx.hxml embeds, with the project's names, the version of wphx and the profile in it. `packages/cli/scripts/test-agent-instructions.py`
		compiles every example of the written file.
	**/
	static function agentInstructions(resource:String, projectId:String, profile:String):String {
		final text = Resource.getString(resource);
		if (text == null) {
			throw new CliFailure("WPHX3300", "this wphx build lacks the agent instructions of a new project", 70, "scaffold-plan");
		}
		final packageName = ScaffoldIdentity.packageName(projectId);
		return text.split("{{NAME}}")
			.join(ScaffoldIdentity.displayName(projectId))
			.split("{{VERSION}}")
			.join("0.0.0")
			.split("{{PROFILE}}")
			.join(profile)
			.split("{{SLUG}}")
			.join(projectId)
			.split("{{OPTION_PREFIX}}")
			.join(projectId.split("-").join("_") + "_")
			.split("{{PACKAGE}}")
			.join(packageName)
			.split("{{PATH}}")
			.join(packageName.split(".").join("/"));
	}

	/** The README's editor setup, which `vscodeSettings` configures. */
	static function editorSetup(kind:ScaffoldKind, packageName:String):String {
		final common = "## Editor setup\n\n"
			+
			"Install the VS Code Haxe extension (`nadako.vshaxe`) and open this folder in VS Code: hover, completion, signature help, go to definition and diagnostics work in its Haxe files. "
			+
			"`.vscode/settings.json` names the Haxe configurations that wphx writes below `.wphx/runtime/ide/`; `wphx new`, `wphx build` and `wphx dev` write them again, and Git leaves them out because they hold paths of this machine.";
		return switch kind {
			case Site: common + "\n\n";
			case Theme:
				final packagePath = "src/" + packageName.split(".").join("/");
				common
				+ " There is one for each compile: the extension switches to the markup configuration in `"
				+ packagePath
				+ "/markup/` and to the server configuration elsewhere.\n\n";
			case Plugin:
				final packagePath = "src/" + packageName.split(".").join("/");
				common
				+ " There is one for each compile: the extension switches to the editor configuration in `"
				+ packagePath
				+ "/editor/`, to the markup configuration in `"
				+ packagePath
				+ "/markup/`, and to the server configuration elsewhere, and restarts its Haxe server for each switch. "
				+
				"After you add the first module to the editor or markup package, run `wphx build` once, or keep `wphx dev` running: until wphx writes the configurations again, the editor can show false errors there. "
				+ "Two things it does not show yet: an error in a block view that a block names (`wphx dev` and `wphx check` report it), and that `import "
				+ packageName
				+ ".editor.*;` in `Site.hx` is used: the editor compile needs it, so keep it although the editor shows it faded.\n\n";
		};
	}

	static function readme(kind:ScaffoldKind, projectId:String, profile:String):String {
		final finalParagraph = switch kind {
			case Site:
				"Pre-release limitation: native site/plugin/block producers and public package installation are not registered yet, so the current build proves only the typed project and deterministic ownership foundation.\n";
			case Plugin:
				"The zero-argument `WordPress.plugin()` declaration derives conventional plugin metadata from the project identity. Pass an inline typed options object only for metadata or behavior you need to override. `hooks: [Hook.action(Hooks.init, Site.onInit), Hook.filter(Hooks.theTitle, Site.filterTitle)]` registers public static Haxe methods as native WordPress actions and filters; Haxe checks each callback against the hook's arguments and return value, and the build compiles the methods into an isolated private PHP closure behind generated `add_action`/`add_filter` adapters. Plain `wphx dev` also starts a WordPress site for the plugin (installed on first use and kept between runs, with its content and admin password), activates the generated plugin, prints that site's admin user and password, and reloads only after complete builds; use `wphx dev --fresh` to replace the site with a new, empty one, and `wphx dev --services=none` for compile/watch-only work. `wphx build` also writes `dist/"
				+ projectId
				+
				".zip`, an ordinary plugin ZIP that a site owner uploads through Plugins > Add New Plugin > Upload Plugin. Hooks beyond the reviewed `Hooks` list, lifecycle APIs, and public package installation remain dependency-gated.\n\n"
				+ "`src/"
				+ ScaffoldIdentity.packageName(projectId).split(".").join("/")
				+
				"/markup/import.hx` and `editor/import.hx` beside it hold the imports of every module in the markup package (server HXX, compiled to PHP) and the editor package (block views, compiled to JavaScript), so those modules start without import lines; add an import there when the package's modules need it. Haxe finds the plugin's own classes, such as a block's attributes class next to `Site.hx`, from these packages without an import.\n";
			case Theme:
				final markup = "src/" + ScaffoldIdentity.packageName(projectId).split(".").join("/") + "/markup/";
				"`Site.hx` declares a classic WordPress theme with `WordPress.theme`: its stylesheet, `assets/theme.css`, one menu location and the templates of three slots of the template hierarchy, `Index`, `Single` and `Page`. The markup function of each template, in `"
				+ markup
				+
				"`, takes a record whose fields name the WordPress values it reads, such as `title`, `link` and `content`, and the generated PHP template reads exactly those with WordPress's own template tags. A misspelt field or slot, a field of another type, and a menu location that no record reads are compile errors. `wphx build` writes the theme in `build/wordpress/"
				+ projectId
				+ "/` and its ZIP, `dist/"
				+ projectId
				+
				".zip`, which a site owner uploads in Appearance > Themes > Add New Theme > Upload Theme. `wphx dev` builds the theme, but does not activate it in its WordPress site yet. `"
				+ markup
				+
				"import.hx` holds the imports of every module of the markup package. The classic themes section of the wphx README lists the slots, the values each record can read, `Templates.external` for a template kept in hand-written PHP, and the limits.\n";
		};
		return "# "
			+ ScaffoldIdentity.displayName(projectId)
			+ "\n\n"
			+ "This project keeps application authority in Haxe, centered on `src/"
			+ ScaffoldIdentity.entryPoint(projectId).split(".").join("/")
			+ ".hx`.\n\n"
			+ "```bash\n"
			+ (kind == Theme ? "" : "wphx dev\n")
			+ "wphx check\n"
			+ "wphx test\n"
			+ "wphx build\n"
			+ "```\n\n"
			+
			"`wphx test` (`npm test`) runs the tests in `test/` on the Haxe interpreter: each public static function without parameters of a `*Test` class is a test, and it fails when it throws. `wphx test --targets interp,php,node` runs them also as PHP and as JavaScript, for a rule that the server and the editor share.\n\n"
			+ editorSetup(kind, ScaffoldIdentity.packageName(projectId))
			+ "Exact profile: `"
			+ profile
			+ "`. Bootstrap JSON, HXML, npm metadata, and the project lock are CLI-owned projections; edit `Site.hx` for normal work.\n\n"
			+ finalParagraph;
	}
}
