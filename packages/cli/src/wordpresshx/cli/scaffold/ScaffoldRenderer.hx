package wordpresshx.cli.scaffold;

import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.Content;
import wordpresshx.cli.WphxVersion;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.scaffold.ScaffoldFile.ScaffoldFileAction;
import wordpresshx.cli.scaffold.ScaffoldFile.ScaffoldOwnership;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldKind;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldMode;
import wordpresshx.cli.project.AgentGuide;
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
					case null: throw new CliFailure("WPHX3001", "wphx new needs a name, such as `wphx new plugin recipe-cards`", 2, "scaffold-plan");
					case value: value;
				}
			case ExistingProject:
				request.requestedProjectId == null ? ScaffoldIdentity.folderProjectId(Path.basename(selectedRoot)) : request.requestedProjectId;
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
		final projectLock = ScaffoldToolchain.lock(projectId, request.profile, config, "package.json", "package-lock.json");
		final files:Array<ScaffoldFile> = [
			gitignore(request.mode, targetRoot),
			new ScaffoldFile(".haxerc", ScaffoldProjection.haxerc(), CliOwned, Create),
			new ScaffoldFile(".wphx/bootstrap/project.hxml", ScaffoldProjection.hxml(entryPoint, ["src"], ["test"]), CliOwned, Create),
			new ScaffoldFile(".wphx/project.lock.json", projectLock, CliOwned, Create),
			new ScaffoldFile("README.md", readme(request.kind, projectId), Authored, Create),
			new ScaffoldFile("package.json", manifest, Authored, Create),
			new ScaffoldFile("package-lock.json", packageLock, Authored, Create),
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
			ScaffoldJson.field("scripts", ScaffoldJson.object([
				ScaffoldJson.field("build", ScaffoldJson.text("wphx build")),
				ScaffoldJson.field("check", ScaffoldJson.text("wphx check")),
				ScaffoldJson.field("dev", ScaffoldJson.text("wphx dev")),
				ScaffoldJson.field("test", ScaffoldJson.text("wphx test"))
			])),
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
				+ "/** The plugin: everything that it adds to WordPress is declared here. Its name and its PHP come from the project. */\n"
				+ "final class Site {\n"
				+ "\tpublic static final definition = WordPress.plugin();\n"
				+ "}\n";
		}
		return "package "
			+ packageName
			+ ";\n\n"
			+ "/** The site. A site project does not build anything for WordPress yet. */\n"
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
		return AgentGuide.text(resource, projectId, ScaffoldIdentity.packageName(projectId))
			.split("{{NAME}}")
			.join(ScaffoldIdentity.displayName(projectId))
			.split("{{VERSION}}")
			.join(WphxVersion.CURRENT)
			.split("{{PROFILE}}")
			.join(profile);
	}

	/** The end of the README's list of folders. `targets` says how the tests can also run. */
	static function testsAndOutput(targets:String):String {
		return
			"- `test/`: tests. Each public static function without parameters of a class whose name ends with `Test` is one test, and it fails when it throws. "
			+ "They run without WordPress. "
			+ targets
			+ "\n"
			+ "- `build/` and `dist/`: what `wphx` writes. A build replaces it, so do not edit it.\n"
			+ "- `wordpress-hx.json`: the folders that `wphx` reads and writes. After you change it, or install another `wphx`, run `wphx lock`.\n"
			+ "- `.wphx/` and the `scripts` of `package.json`: `wphx` writes them. Leave them as they are.\n\n";
	}

	/** The README's editor setup, which `vscodeSettings` configures. */
	static function editorSetup(kind:ScaffoldKind, packageName:String):String {
		final common = "## VS Code\n\n"
			+ "Install the Haxe extension (`nadako.vshaxe`) and open this folder: completion, hover, go to definition and error marks work in the Haxe files. "
			+ "`.vscode/settings.json` names the files that the extension reads. They are in `.wphx/runtime/ide/`. "
			+ "`wphx new`, `wphx build` and `wphx dev` write them for this computer, and Git leaves them out.\n";
		final source = "src/" + packageName.split(".").join("/") + "/";
		return switch kind {
			case Site: common;
			case Theme: common
				+ "\nThe extension reads another file for `"
				+ source
				+ "markup/` than for the rest, and changes it by itself.\n";
			case Plugin: common
				+ "\nThe extension reads one file for `"
				+ source
				+ "editor/`, one for `"
				+ source
				+ "markup/` and one for the rest, and starts Haxe again when you go from one to another. Three things to know:\n\n"
				+
				"- After you add the first module to one of those two folders, run `wphx build` once, or keep `wphx dev` running. Before that, VS Code can mark errors that are none.\n"
				+ "- It does not mark an error in a block view that a block names. `wphx dev` and `wphx check` report it.\n"
				+ "- When `Site.hx` has `import "
				+ packageName
				+ ".editor.*;`, it shows that line faded, as if nothing used it. Keep it: the editor's build needs it.\n";
		};
	}

	/** The new project's README: what to run, what is where, and what not to edit. */
	static function readme(kind:ScaffoldKind, projectId:String):String {
		final packageName = ScaffoldIdentity.packageName(projectId);
		final source = "src/" + packageName.split(".").join("/") + "/";
		final built = "`build/wordpress/" + projectId + "/`, and its ZIP, `dist/" + projectId + ".zip`";
		final guide = "`AGENTS.md` is written for AI agents, and it is a good start for people too: it shows what to write, with examples.\n\n";
		final about = switch kind {
			case Plugin: "A WordPress plugin, written in Haxe with WordPressHx. `"
				+ source
				+ "Site.hx` declares everything that the plugin adds to WordPress. "
				+ "`wphx` checks it and writes the PHP, the JavaScript and the ZIP.\n\n";
			case Theme: "A classic WordPress theme, written in Haxe with WordPressHx. `"
				+ source
				+ "Site.hx` declares the theme: its stylesheet, its menu location and its templates. `wphx` checks it and writes the PHP and the ZIP.\n\n";
			case Site: "A WordPressHx project for a site. A site project does not build anything for WordPress yet: "
				+ "for a plugin or a theme, use `wphx new plugin` or `wphx new theme`.\n\n";
		};
		final dev = switch kind {
			case Plugin: "wphx dev      # build on each save, and try the plugin in a WordPress site (needs Docker)\n";
			case Theme: "wphx dev --services=none    # build on each save\n";
			case Site: "";
		};
		final commands = dev
			+ "wphx check    # do everything that a build checks, and publish no files\n"
			+ "wphx test     # run the tests in test/, without WordPress\n"
			+ (kind == Site ? "" : "wphx build    # write the " + (kind == Theme ? "theme" : "plugin") + " and its ZIP\n");
		final details = switch kind {
			case Site: "";
			case Plugin:
				"`wphx dev` prints the address of the site, its admin user and the password. The site keeps its content until `wphx dev --fresh`. "
				+ "`wphx build` writes the plugin in "
				+ built
				+ ", which a site owner uploads in Plugins > Add New Plugin > Upload Plugin.\n\n"
				+ guide
				+ "## What is where\n\n"
				+ "- `"
				+ source
				+ "`: the plugin's code. It runs in PHP.\n"
				+ "- `"
				+ source
				+ "markup/`: functions that return HTML for the server. They run in PHP too.\n"
				+ "- `"
				+ source
				+ "editor/`: block views and sidebars. They run in the browser.\n"
				+ "- `import.hx` in those two folders: the imports of every module there, so a new file starts without import lines.\n"
				+ "- `assets/`: stylesheets.\n"
				+
				testsAndOutput("`wphx test --targets interp,php,node` runs them also as PHP and as JavaScript, for a rule that the server and the editor share.");
			case Theme:
				"`wphx build` writes the theme in "
				+ built
				+ ", which a site owner uploads in Appearance > Themes > Add New Theme > Upload Theme. "
				+ "`wphx dev` does not show a theme in its WordPress site yet.\n\n"
				+ guide
				+ "## What is where\n\n"
				+ "- `"
				+ source
				+ "markup/`: one file for each template. A template's function takes a record, and the fields of the record name what it reads from WordPress, "
				+ "such as `title`, `link` and `content`. A wrong name or type is a compile error.\n"
				+ "- `"
				+ source
				+ "markup/import.hx`: the imports of every module there, so a new file starts without import lines.\n"
				+ "- `assets/theme.css`: the stylesheet.\n"
				+ testsAndOutput("`wphx test --targets interp,php` runs them also as PHP.");
		};
		return "# "
			+ ScaffoldIdentity.displayName(projectId)
			+ "\n\n"
			+ about
			+ "```bash\n"
			+ commands
			+ "```\n\n"
			+ details
			+ editorSetup(kind, packageName);
	}
}
