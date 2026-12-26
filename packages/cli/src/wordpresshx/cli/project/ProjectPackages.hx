package wordpresshx.cli.project;

import haxe.Exception;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.Content;
import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.MachinePaths;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonValue;

/** One entry of the bundler's report on npm packages. ProjectPackageReport in packages/gutenberg/build-tooling/webpack.config.cjs says what each field holds. **/
typedef PackageEntry = {
	final kind:String;
	final importer:String;
	final request:String;
	final target:String;
	final detail:String;
	final from:String;
	final entry:String;
}

/** What is wrong with an import or a package, and what the author can do. **/
typedef PackageProblem = {
	final message:String;
	final fix:String;
}

/** The part of Node's `module` that the pinned hxnodejs lacks. **/
@:jsRequire("module")
private extern class NodeModule {
	static final builtinModules:Array<String>;
}

/**
	The npm packages that a project's browser code uses, from Haxe or from a
	`.tsx` file:

	```haxe
	@:jsRequire("chart-kit", "Sparkline")
	extern function Sparkline(props:SparklineProps):BrowserNode;
	```

	The bundled code may use a package that `package.json` names under
	`dependencies`, and it comes from the project's `node_modules`, where npm
	installed it; a build never uses the network. `link` gives the bundler and
	TypeScript those packages and no other, so a package that is installed for
	the bundler cannot take the place of a missing one. `react`, `react-dom`
	and `@wordpress/...` stay the scripts that WordPress loads, also where a
	package imports them, so that a page has one React.

	webpack reports the packages that are really in the bundle, and `check`
	judges those on every build, also when `wphx dev` uses its last bundle
	again: the installed version must be the one in `package-lock.json`, and
	the license one that a plugin may contain (`PackageLicense`), unless
	`package.json` names the package and its license as an exception:

	```json
	"wphx": {"licenseExceptions": {"chart-kit": "SEE LICENSE IN EULA.txt"}}
	```

	The plugin publishes the license texts of those packages (`notices`), as
	most licenses ask for.
**/
class ProjectPackages {
	/** The links, in the folder that is bundled; a name that no Haxe package has, so that Genes writes nothing there. **/
	public static inline final DIRECTORY = "project-packages";

	/** The published file with the licenses, from the plugin's folder. **/
	public static inline final LICENSES = "third-party-licenses.txt";

	/** A name that npm accepts, so that a link never leaves its folder. **/
	static final NAME = ~/^(?:@[a-z0-9~-][a-z0-9._~-]*\/)?[a-z0-9~-][a-z0-9._~-]*$/i;

	/** `LICENSE`, `MIT-LICENSE.txt`, `UNLICENSE`, `COPYING.md`, `ThirdPartyNotices.txt`, but no program or data. **/
	static final LICENSE_FILE = ~/licen[cs]e|copying|copyright|notice/i;

	static final CODE_FILE = ~/\.(?:[cm]?[jt]sx?|json|map|css|html)$/i;

	/** Where npm installed a package, in a path that can go on into the package. **/
	static final INSTALLED = ~/^node_modules\/(?:@[^\/]+\/)?[^\/]+(?:\/node_modules\/(?:@[^\/]+\/)?[^\/]+)*/;

	/** Characters that steer a terminal or start another line, and those that change the direction of a text. **/
	static final CONTROL = ~/[\x00-\x1f\x7f-\x9f\u2028-\u202e\u2066-\u2069]+/g;

	/** The same in a text of several lines, without the tab and the end of a line. **/
	static final CONTROL_IN_LINES = ~/[\x00-\x08\x0b-\x1f\x7f-\x9f\u2028-\u202e\u2066-\u2069]+/g;

	static inline final RULE = "================================================================================";

	final context:ProjectContext;
	final manifest:JsonValue;
	final lock:JsonValue;

	/** The names under `dependencies`. **/
	final dependencies:Array<String>;

	/** Reads the project's `package.json` and `package-lock.json`, once for a build. **/
	public function new(context:ProjectContext) {
		this.context = context;
		manifest = projectJson(context, context.bootstrap.packageManifestPath);
		lock = projectJson(context, context.bootstrap.packageLockPath);
		dependencies = names(manifest, "dependencies");
	}

	/**
		Make the folder of links in `tsxRoot`, the folder that is bundled;
		whether it has a package of the project. The project's lock file goes
		beside the links, so that a last bundle is not used again, and its
		types not left unchecked, after npm installed another version
		(LastEditorBundles.key).
	**/
	public function link(tooling:String, tsxRoot:String):Bool {
		// The types of WordPress's React.
		final links = [
			for (name in ["@types/react", "@types/react-dom"])
				name => Path.join(tooling, "node_modules", name)
		];
		var any = false;
		for (name in dependencies.concat(names(manifest, "devDependencies").filter(name -> StringTools.startsWith(name, "@types/")))) {
			if (!links.exists(name) && NAME.match(name) && !ofWordPress(name) && isInstalled(name)) {
				links.set(name, Fs.realpathSync(folder("node_modules/" + name)));
				any = true;
			}
		}
		for (name => target in links) {
			final path = Path.join(tsxRoot, DIRECTORY, name);
			ProjectTypeScript.ensureDirectory(Path.dirname(path));
			Fs.symlinkSync(target, path, "dir");
		}
		if (any) {
			Fs.writeFileSync(Path.join(tsxRoot, DIRECTORY, "package-lock.json"),
				ProjectFiles.read(context.bootstrap.root, context.bootstrap.packageLockPath, "consumer npm lock", "asset-build"));
		}
		return any;
	}

	/** Whether the generated file `source` imports a package that the project names. **/
	public function usedBy(source:String):Bool {
		return Lambda.exists(dependencies, name -> source.indexOf(" from \"" + name + "\"") >= 0
			|| source.indexOf(" from \"" + name + "/") >= 0);
	}

	/**
		What stands for npm's last install in this project, for `wphx dev`: a
		first `npm install` or an `npm ci` changes neither `package.json` nor
		`package-lock.json`. Null while there is none or npm is writing its
		files, and "" for a project that names no package.
	**/
	public static function installed(context:ProjectContext):Null<String> {
		return try {
			final manifest = projectJson(context, context.bootstrap.packageManifestPath);
			names(manifest, "dependencies").length == 0 ? "" : ProjectJson.digest(Fs.readFileSync(Path.join(context.bootstrap.root, INSTALL_RECORD)));
		} catch (_:Exception) {
			null;
		}
	}

	/** npm's own record of what it installed; it writes the file last. **/
	public static inline final INSTALL_RECORD = "node_modules/.package-lock.json";

	/** The entries of the bundler's report; none when it stopped before it wrote one. **/
	public static function read(path:String):Array<PackageEntry> {
		if (!Fs.existsSync(path)) {
			return [];
		}
		return switch JsonParser.parse(Fs.readFileSync(path).toString("utf8")) {
			case ArrayValue(values):
				[
					for (value in values)
						{
							kind: text(value, "kind"),
							importer: text(value, "importer"),
							request: text(value, "request"),
							target: text(value, "target"),
							detail: text(value, "detail"),
							from: text(value, "from"),
							entry: text(value, "entry")
						}
				];
			case _: [];
		};
	}

	/** Refuse a bundle that needs what a plugin cannot ship, at the import in the project's own code that led to it. **/
	public function check(entries:Array<PackageEntry>, entryPath:Null<String>, paths:MachinePaths):Void {
		refuse("WPHX3510", "the browser code needs what wphx cannot bundle:", entries, problemOf, entryPath, paths);
		refuse("WPHX3511", "the bundle has npm packages that the plugin may not contain:", entries,
			entry -> entry.kind == "bundled" ? licenseProblem(entry.target) : null, entryPath, paths);
	}

	function refuse(code:String, title:String, entries:Array<PackageEntry>, judge:PackageEntry->Null<PackageProblem>, entryPath:Null<String>,
			paths:MachinePaths):Void {
		final errors:Array<HaxeError> = [];
		final fixes:Array<String> = [];
		for (entry in entries) {
			final problem = judge(entry);
			if (problem == null) {
				continue;
			}
			final position = ProjectTypeScript.importPosition(context, entry.from, entry.entry);
			if (!Lambda.exists(errors, known -> known.message == problem.message && known.position?.label() == position?.label())) {
				errors.push(new HaxeError(position, problem.message));
			}
			if (fixes.indexOf(problem.fix) < 0) {
				fixes.push(problem.fix);
			}
		}
		if (errors.length > 0) {
			throw ProjectTypeScript.failure(code, title, errors, fixes, entryPath, paths);
		}
	}

	function problemOf(entry:PackageEntry):Null<PackageProblem> {
		final target = nameOf(entry.target);
		return switch entry.kind {
			case "missing" | "refused": importProblem(entry.importer, entry.request);
			case "bundled":
				// An alias in npm gives a package another folder.
				final name = ofWordPress(target) ? target : text(packageJson(entry.target), "name");
				ofWordPress(name) ? copyProblem(entry.importer, entry.request, name) : installProblem(entry.target);
			case "url":
				{
					message: (entry.importer == "" ? "`import.meta.url`" : "the npm package `" + target + "` uses `import.meta.url`, which")
						+ " is the address of a module's file, and wphx publishes a script, which has none",
					fix: entry.importer == "" ? "Remove `import.meta.url`." : "Import a file of the package that does not use it, or use another package."
				};
			case "unreadable" | "asset":
				{message: "the npm package `"
					+ target
					+ "` needs `"
					+ entry.detail
					+ "`, and wphx bundles only the JavaScript and JSON of a package",
					fix: "Import a file of the package that does not need it. Put a package's CSS in the stylesheet that the block's `style` names."
				};
			// A file of the project itself is left to the inventory of the bundle (WPHX3505).
			case "chunk" if (entry.importer == "" && StringTools.startsWith(entry.request, ".")): null;
			case "chunk":
				{
					message: (entry.importer == "" ? "`import()`" : "the npm package `" + nameOf(entry.importer) + "`")
						+ " loads `"
						+ entry.request
						+ "` later, as a script of its own, and wphx publishes one script",
					fix: entry.importer == "" ? "Use an `import` declaration in place of `import()`." : "Import a file of the package that has all of its code, or use another package."
				};
			case _: null;
		};
	}

	/** Why the import of `request` in the package at `importer`, or in the project's own code (""), leads to nothing that wphx bundles. **/
	public function importProblem(importer:String, request:String):PackageProblem {
		final own = importer == "";
		final other = otherPackage(importer);
		final parts = request.split("/");
		final name = parts.slice(0, StringTools.startsWith(request, "@") ? 2 : 1).join("/");
		final install = "Run `npm install " + name + "` in the project folder.";
		final problem:PackageProblem = if (!NAME.match(name)) {
			{
				message: own ? "is not a script that WordPress loads, an npm package of the project or one of its TypeScript files" : "is no file that wphx can bundle",
				fix: own ? ProjectTypeScript.IMPORT_FIX : other
			};
		} else if (NodeModule.builtinModules.indexOf(request) >= 0) {
			{message: "is a module of Node that a browser does not have", fix: own ? "Remove the import: this code runs in the browser." : other};
		} else if (ofWordPress(name)) {
			return copyProblem(importer, request, name);
		} else if (own && names(manifest, "devDependencies").indexOf(name) >= 0 && dependencies.indexOf(name) < 0) {
			// Without the option, npm leaves it where it is.
			{
				message: "is only under `devDependencies` in `package.json`",
				fix: "Run `npm install --save-prod " + name + "` in the project folder."
			};
		} else if (own && dependencies.indexOf(name) < 0) {
			{message: "is not under `dependencies` in `package.json`", fix: install};
		} else if (isLink(folder("node_modules"))) {
			{
				message: "is not installed in the project, whose `node_modules` is a link to another folder",
				fix: "Run `npm install` in the project folder; it makes a folder of the project's own."
			};
		} else if (isLink(folder("node_modules/" + name))) {
			{
				message: "is a link in `node_modules` to another folder, so `package-lock.json` does not say what is in it",
				fix: "Pack that folder with `npm pack`, and install the `.tgz` file in the project with `npm install`."
			};
		} else if (!isInstalled(name)) {
			{message: "is not installed in the project", fix: own ? "Run `npm install` in the project folder." : install};
		} else {
			{
				message: "leads to no file of the installed package that a browser can load",
				fix: own ? "Correct the import: the `exports` in the package's `package.json` name its files." : other
			};
		}
		return {message: subject(importer, request) + problem.message, fix: problem.fix};
	}

	/** Why the import of `request` would give the page a second `name`, one of the packages that WordPress loads. **/
	static function copyProblem(importer:String, request:String, name:String):PackageProblem {
		return {message: subject(importer, request)
			+ "is not a script that WordPress loads"
			+ (request == name || StringTools.startsWith(request, name + "/") ? "" : " but a copy of `" + name + "`")
			+ ", and a plugin must not have a copy of its own of React or of WordPress's packages",
			fix: importer == "" ? "Import from `react`, `react-dom` or a `@wordpress/...` package that WordPress loads as a script." : otherPackage(importer)
		};
	}

	static function subject(importer:String, request:String):String {
		return importer == "" ? "`" + request + "` " : "the npm package `" + nameOf(importer) + "` imports `" + request + "`, which ";
	}

	static function otherPackage(importer:String):String {
		return "Use another package, or a version of `" + nameOf(importer) + "` that does not import it.";
	}

	/** Whether the installed package is the one that `package-lock.json` names. **/
	function installProblem(bundled:String):Null<PackageProblem> {
		// A package that another one ships inside its own files came with that one.
		final path = INSTALLED.match(bundled) ? INSTALLED.matched(0) : bundled;
		final packages = field(lock, "packages");
		final locked = packages == null ? null : field(packages, path);
		final version = text(packageJson(path), "version");
		return if (locked == null) {
			{
				message: "`package-lock.json` does not have the installed npm package `" + nameOf(path) + "`",
				fix: "Run `npm install` in the project folder."
			};
		} else if (text(locked, "version") != version) {
			{message: "the installed npm package `"
				+ nameOf(path)
				+ "` is version "
				+ version
				+ ", but `package-lock.json` has version "
				+ text(locked, "version"),
				fix: "Run `npm ci` in the project folder; it installs the versions in `package-lock.json`."
			};
		} else {
			null;
		};
	}

	function licenseProblem(path:String):Null<PackageProblem> {
		final name = nameOf(path);
		final installed = packageJson(path);
		final license = licenseOf(installed);
		final settings = field(manifest, "wphx");
		final exceptions = settings == null ? null : field(settings, "licenseExceptions");
		final exception = exceptions == null ? null : field(exceptions, name);
		final excepted = switch exception {
			case StringValue(value): value == license;
			case _: false;
		};
		return PackageLicense.compatible(license) || excepted ? null : {message: "the npm package `"
			+ name
			+ "` "
			+ text(installed, "version")
			+ (license == "" ? " names no license" : " has the license `" + license + "`, which is not on wphx's list of licenses that fit the GPL"),
			fix: "Use another package. If you know that the plugin may contain this one, write that in `package.json`: `\"wphx\": {\"licenseExceptions\": {"
			+ quoted(name)
			+ ": "
			+ quoted(license)
			+ "}}`."};
	}

	/** The license that a `package.json` names, also in the two older forms: an object with a `type`, and a list of them. **/
	static function licenseOf(manifest:JsonValue):String {
		return switch [field(manifest, "license"), field(manifest, "licenses")] {
			case [StringValue(_), _]: text(manifest, "license");
			case [ObjectValue(fields), _]: text(ObjectValue(fields), "type");
			case [_, ArrayValue(licenses)]: [for (license in licenses) text(license, "type")].join(" OR ");
			case _: "";
		};
	}

	/** The packages that import the script of WordPress with this handle, as the end of a sentence; "" when only the project's own code does. **/
	public static function importersOf(entries:Array<PackageEntry>, handle:String):String {
		final found:Array<String> = [];
		for (entry in entries) {
			// As @wordpress/dependency-extraction-webpack-plugin names the scripts.
			final script = switch entry.request {
				case "lodash-es": "lodash";
				case "@babel/runtime/regenerator": "regenerator-runtime";
				case request: StringTools.replace(StringTools.replace(request, "@wordpress/", "wp-"), "/", "-");
			};
			final name = "`" + nameOf(entry.importer) + "`";
			if (entry.kind == "script" && script == handle && found.indexOf(name) < 0) {
				found.push(name);
			}
		}
		return found.length == 0 ? "" : " (imported by the npm package " + found.join(" and ") + ")";
	}

	/**
		The published text with the license of each package in the plugin's
		scripts; null when they have none. Babel's output can use helpers of
		`@babel/runtime`, which are installed for the bundler in `tooling`.
	**/
	public function notices(entries:Array<PackageEntry>, tooling:String):Null<String> {
		final sections:Array<String> = [];
		for (entry in entries) {
			final directory = switch entry.kind {
				case "bundled": folder(entry.target);
				case "helper": Path.join(tooling, "node_modules/@babel/runtime");
				case _: continue;
			};
			final section = notice(directory);
			// Two installed copies of one version have the same texts.
			if (sections.indexOf(section) < 0) {
				sections.push(section);
			}
		}
		// Each starts with the name of its package.
		sections.sort(Content.compareText);
		return sections.length == 0 ? null : "This plugin contains code from the npm packages below.\n" + [for (section in sections) "\n" + section].join("");
	}

	static function notice(directory:String):String {
		final installed = JsonParser.parse(Fs.readFileSync(Path.join(directory, "package.json")).toString("utf8"));
		// Not the folder: an alias in npm gives a package another one.
		final name = text(installed, "name");
		final title = (name == "" ? nameOf(directory) : name) + " " + text(installed, "version");
		final author = switch field(installed, "author") {
			case null: "";
			case StringValue(_): text(installed, "author");
			case value: text(value, "name") + (text(value, "email") == "" ? "" : " <" + text(value, "email") + ">");
		};
		final files = [
			for (name in Fs.readdirSync(directory))
				if (LICENSE_FILE.match(name) && !CODE_FILE.match(name) && Fs.lstatSync(Path.join(directory, name)).isFile()) name
		];
		files.sort(Content.compareText);
		// The license before the notice.
		files.sort((left, right) -> (isNotice(left) ? 1 : 0) - (isNotice(right) ? 1 : 0));
		final texts = [
			for (index => name in files)
				(index == 0 && !isNotice(name) ? "" : CONTROL.replace(name, " ") + ":\n\n") + lines(Path.join(directory, name)) + "\n"
		];
		return [
			RULE,
			title,
			"License: " + (licenseOf(installed) == "" ? "not named" : licenseOf(installed))
		].concat(author == "" ? [] : ["Author: " + author]).concat([
			RULE,
			"",
			texts.length == 0 ? "The package has no license file.\n" : texts.join("\n")
		]).join("\n");
	}

	static function quoted(value:String):String {
		return ProjectJson.encode(ProjectJson.text(value));
	}

	/** The text of a license file, without what would steer a terminal. **/
	static function lines(path:String):String {
		final text = ~/\r\n?/g.replace(Fs.readFileSync(path).toString("utf8"), "\n");
		return StringTools.trim(CONTROL_IN_LINES.replace(text, ""));
	}

	static function isNotice(name:String):Bool {
		return name.toLowerCase().indexOf("notice") >= 0;
	}

	/** Whether the package is one whose only copy is the one that WordPress loads. **/
	static function ofWordPress(name:String):Bool {
		return name == "react" || name == "react-dom" || StringTools.startsWith(name, "@wordpress/");
	}

	/** The name of the package at this path from the project root; "" for the project's own code. **/
	static function nameOf(path:String):String {
		return path.substr(path.lastIndexOf("node_modules/") + (path == "" ? 1 : "node_modules/".length));
	}

	function folder(path:String):String {
		return Path.join(context.bootstrap.root, path);
	}

	/** Whether npm put the package in the project. A linked one is somewhere else, where the bundler's report would not have it. **/
	function isInstalled(name:String):Bool {
		return try Fs.realpathSync(folder("node_modules/" + name)) == Path.join(Fs.realpathSync(context.bootstrap.root), "node_modules",
			name) catch (_:Exception) false;
	}

	static function isLink(path:String):Bool {
		return try Fs.lstatSync(path).isSymbolicLink() catch (_:Exception) false;
	}

	static function projectJson(context:ProjectContext, path:String):JsonValue {
		return ProjectJson.parseStrict(ProjectFiles.read(context.bootstrap.root, path, "npm file", "asset-build"), path);
	}

	function packageJson(path:String):JsonValue {
		final file = path + "/package.json";
		try {
			return JsonParser.parse(Fs.readFileSync(folder(file)).toString("utf8"));
		} catch (error:Exception) {
			throw new CliFailure("WPHX3510", "cannot read " + file + ": " + error.message, 6, "asset-build", file,
				["Run `npm ci` in the project folder; it installs the packages again."]);
		}
	}

	/** The names of the members of an object in a JSON object; none when it has no such object. **/
	static function names(value:JsonValue, group:String):Array<String> {
		return switch field(value, group) {
			case ObjectValue(fields): [for (field in fields) field.name];
			case _: [];
		};
	}

	static function field(value:JsonValue, name:String):Null<JsonValue> {
		return switch value {
			case ObjectValue(fields): Lambda.find(fields, field -> field.name == name)?.value;
			case _: null;
		};
	}

	/** The text of a member, on one line, as wphx prints what a package says; "" when there is none. **/
	static function text(value:JsonValue, name:String):String {
		return switch field(value, name) {
			case StringValue(text): StringTools.trim(CONTROL.replace(text, " "));
			case _: "";
		};
	}
}
