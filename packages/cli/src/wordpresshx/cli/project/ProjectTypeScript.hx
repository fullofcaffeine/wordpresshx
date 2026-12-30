package wordpresshx.cli.project;

import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.HaxeReport.HaxeNote;
import wordpresshx.cli.MachinePaths;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.SourcePosition;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	The TypeScript files in a project's source roots, such as a React
	component that an editor view uses through an extern:

	```haxe
	@:jsRequire("src/typed/news/editor/StarRating.tsx", "StarRating")
	extern function StarRating(props:StarRatingProps):BrowserNode;
	```

	`copy` puts them below `DIRECTORY` in the folder that is bundled, by their
	paths from the project root, and the webpack configuration looks there
	for an import that is no relative path. In that folder and not in the
	project, so that the bundle's inputs are all in one place
	(LastEditorBundles.key), and apart from the TSX that Genes writes, which
	has a `StarRating.tsx` of its own for a `StarRating.hx`.

	`check` then runs TypeScript, which is part of the bundler's installed
	packages, on the generated TSX with these files. Genes writes the types
	of the Haxe code, so an extern whose props differ from the component's is
	an error where a view uses it.
**/
class ProjectTypeScript {
	/** A name that no Haxe package has, so that Genes writes nothing there. */
	public static inline final DIRECTORY = "project-sources";

	static inline final CONFIGURATION = "tsconfig.json";
	static inline final MODULES = "wordpress-modules.d.ts";

	static final ERROR = ~/^(.+?)\(([0-9]+),([0-9]+)\): error (TS[0-9]+: .*)$/;
	static final NAME = ~/^[A-Za-z_$][A-Za-z0-9_$]*/;
	static final IMPORTED = ~/^import .* from "([^"]+)"/;

	/** TypeScript's errors for an import that leads to no file. */
	static final NOT_FOUND = ~/^TS(?:2307|2882): /;

	/** TypeScript's error for a package that is only JavaScript, which Haxe code uses with the type of its extern alone. */
	static final UNTYPED = ~/^TS7016: .* module '([^']+)'/;

	/** TypeScript's errors for the name of a type that is not declared, which Genes writes only for a type of a package. */
	static final UNDECLARED = ~/^TS(?:2304|2694): /;

	/** The module that such an error names, when it is no relative path. */
	static final MODULE = ~/module '([^.'\/][^']*)'/;

	public static inline final IMPORT_FIX = "Import `react`, a `@wordpress/...` package that WordPress loads as a script, an npm package that `package.json` names under `dependencies`, or one of the project's own `.ts` and `.tsx` files. "
		+ "Put CSS in the stylesheet that the block's `style` names.";
	static inline final COMPONENT_FIX = "Make the two agree: correct the Haxe type beside the `@:jsRequire`, the code that uses it, or the TypeScript file.";
	static inline final FILE_FIX = "Correct the TypeScript file; wphx checks it with TypeScript's `strict` rules.";

	/** Copy the project's TypeScript files into the folder that is bundled; whether there are any. */
	public static function copy(context:ProjectContext, tsxRoot:String):Bool {
		final files = files(context);
		for (file in files) {
			final target = Path.join(tsxRoot, DIRECTORY, file);
			ensureDirectory(Path.dirname(target));
			Fs.writeFileSync(target, ProjectFiles.read(context.bootstrap.root, file, "TypeScript file", "asset-build"));
		}
		return files.length > 0;
	}

	static function files(context:ProjectContext):Array<String> {
		return [
			for (file in ProjectContract.array(context.effectiveInputs, "files", "effective inputs"))
				if (ProjectContract.string(file, "role",
					"effective input") == EffectiveInputs.TYPESCRIPT_ROLE) ProjectContract.string(file, "path", "effective input")
		];
	}

	/**
		Check the generated TSX entries, every file that they import,
		and the project's `.d.ts` files. TypeScript finds the types of the
		project's npm packages (`ProjectPackages.link`), and for React those of
		WordPress's version, also where a package names them; it finds no
		package that is there only because the bundler uses it.
		WordPress's other packages have no types here, as those are not
		in every install, and so TypeScript can miss a type of theirs that
		the generated code names (`concerns`).
	**/
	public static function check(context:ProjectContext, npm:ProjectPackages, tooling:String, tsxRoot:String, entries:Array<String>, entryPath:Null<String>,
			paths:MachinePaths):Void {
		final packages = Path.join(tooling, "node_modules");
		// TypeScript looks for packages in a folder of this name; the bundler's own takes its place afterwards.
		final linked = Path.join(tsxRoot, "node_modules");
		Fs.symlinkSync(ProjectPackages.DIRECTORY, linked, "dir");
		Fs.writeFileSync(Path.join(tsxRoot, MODULES), "declare module \"@wordpress/*\";\n");
		Fs.writeFileSync(Path.join(tsxRoot, CONFIGURATION), ProjectJson.encode(ProjectJson.object([
			"compilerOptions" => ProjectJson.object([
				"strict" => true,
				"noEmit" => true,
				"jsx" => "react-jsx",
				"target" => "es2022",
				"lib" => ["es2023", "dom", "dom.iterable"],
				"module" => "esnext",
				"moduleResolution" => "bundler",
				"esModuleInterop" => true,
				"allowImportingTsExtensions" => true,
				"noUncheckedSideEffectImports" => true,
				"skipLibCheck" => true,
				"types" => ([] : Array<String>),
				"typeRoots" => ["./" + ProjectPackages.DIRECTORY + "/@types"],
				"paths" => ProjectJson.object([
					"react" => [Path.join(packages, "@types/react")],
					"react/*" => [Path.join(packages, "@types/react/*")],
					"react-dom" => [Path.join(packages, "@types/react-dom")],
					"@wordpress/element" => [Path.join(packages, "@wordpress/element")],
					"*" => ["./" + DIRECTORY + "/*"]
				])
			]),
			"files" => entries.concat([MODULES]).concat([
				for (file in files(context))
					if (StringTools.endsWith(file, ".d.ts")) DIRECTORY + "/" + file
			])
		])));
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(NodeGlobals.process().execPath, [
			Path.join(packages, "typescript/bin/tsc"),
			"--project",
			CONFIGURATION,
			"--pretty",
			"false"
		], {
			cwd: tsxRoot,
			encoding: "utf8",
			timeout: 300000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		Fs.unlinkSync(linked);
		CompileInterrupted.check(result, "the TypeScript check", "asset-build");
		final errors:Array<HaxeError> = [];
		final fixes:Array<String> = [];
		final output = Std.string(result.stdout);
		var read = result.error == null && result.status == 0;
		var concerned = false;
		for (line in output.split("\n")) {
			if (ERROR.match(line)) {
				read = true;
				final file = ERROR.matched(1);
				final message = ERROR.matched(4);
				final lineNumber = number(ERROR.matched(2));
				final column = number(ERROR.matched(3));
				final own = StringTools.startsWith(file, DIRECTORY + "/");
				concerned = own || concerns(context, npm, tsxRoot, file, message);
				if (!concerned) {
					continue;
				}
				final missing = NOT_FOUND.match(message) && MODULE.match(message) ? npm.importProblem("", MODULE.matched(1)) : null;
				errors.push(new HaxeError(own ? position(file.substr(DIRECTORY.length + 1), lineNumber,
					column) : haxePosition(context, tsxRoot, file, lineNumber, column),
					UNTYPED.match(message) ? "TS7016: the npm package `"
						+ UNTYPED.matched(1)
						+ "` has no types" : missing == null ? message : message
						+ " "
						+ missing.message
						+ "."));
				final fix = if (UNTYPED.match(message)) {
					untypedFix(UNTYPED.matched(1));
				} else if (missing != null) {
					missing.fix;
				} else {
					NOT_FOUND.match(message) ? IMPORT_FIX : own ? FILE_FIX : COMPONENT_FIX;
				};
				if (fixes.indexOf(fix) < 0) {
					fixes.push(fix);
				}
			} else if (concerned && StringTools.startsWith(line, " ")) {
				errors[errors.length - 1].notes.push(new HaxeNote(null, StringTools.trim(line)));
			}
		}
		if (read && errors.length == 0) {
			return;
		}
		if (!read) {
			throw new CliFailure("WPHX3509",
				"TypeScript did not check the project's TypeScript files: " + StringTools.trim(output + "\n" + Std.string(result.stderr)), 6, "asset-build",
				entryPath, [
					"Delete the folder with the bundler that `wphx setup` names, and run `wphx setup` again. In a checkout of the repository, run bash packages/gutenberg/scripts/install-build-tooling.sh there."
				], null, null, paths);
		}
		throw failure("WPHX3509", "the project's TypeScript and its Haxe code do not agree:", errors, fixes, entryPath, paths);
	}

	static function untypedFix(name:String):String {
		final types = "@types/" + StringTools.replace(StringTools.startsWith(name, "@") ? name.substr(1) : name, "/", "__");
		return "If npm has types for it, run `npm install --save-dev "
			+ types
			+ "`. If not, write a `.d.ts` file in a source root with `declare module \""
			+ name
			+ "\";` or, better, with the types that you use.";
	}

	/**
		Whether an error in the TSX that Genes wrote is about the project's
		TypeScript or an npm package: the module imports one, and the error is
		not that a type has no declaration here, as those of WordPress's packages.
	**/
	static function concerns(context:ProjectContext, npm:ProjectPackages, tsxRoot:String, file:String, message:String):Bool {
		final generated = Fs.readFileSync(Path.join(tsxRoot, file)).toString("utf8");
		return !UNDECLARED.match(message)
			&& !UNTYPED.match(message)
			&& (NOT_FOUND.match(message)
				|| npm.usedBy(generated)
				|| Lambda.exists(context.bootstrap.sourceRoots, root -> generated.indexOf(" from \"" + root + "/") >= 0));
	}

	/**
		The place in the project's Haxe code of an error in the TSX that Genes
		wrote for it: Genes writes one file for each module. It has a line
		only where that line is certain, as Genes writes inlined functions
		where they are used and static fields where they are initialized, so
		the order of two uses can differ:

		- in an import, the one `@:jsRequire` with that file and export;
		- at a component's tag or one of its props, when both files have one
		  tag of that name.

		Anywhere else, such as at a function's argument, it is the file.
	**/
	static function haxePosition(context:ProjectContext, tsxRoot:String, file:String, line:Int, column:Int):Null<SourcePosition> {
		final generated = Fs.readFileSync(Path.join(tsxRoot, file)).toString("utf8");
		final lines = generated.split("\n");
		final text = lines[line - 1];
		final name = NAME.match(text.substr(column - 1)) ? NAME.matched(0) : "";
		if (IMPORTED.match(text)) {
			final place = externPosition(context, IMPORTED.matched(1), name);
			if (place != null) {
				return place;
			}
		}
		final module = file.substr(0, file.length - Path.extname(file).length) + ".hx";
		final source = Lambda.find([for (root in context.bootstrap.sourceRoots) root + "/" + module],
			path -> ProjectFiles.existsRegular(context.bootstrap.root, path));
		if (source == null) {
			return null;
		}
		final before = lines.slice(0, line - 1).concat([text.substr(0, column - 1)]).join("\n");
		final tag = tagAt(before, name, ~/^=[^=>]/.match(text.substr(column - 1 + name.length)));
		if (tag != null) {
			final haxe = read(context, source);
			final written = haxe.split("<" + tag);
			final same = new EReg("<" + tag + "(?![A-Za-z0-9_$.])", "g");
			if (written.length == 2 && !inComment(written[0]) && same.split(haxe).length == 2 && same.split(generated).length == 2) {
				return position(source, written[0].split("\n").length);
			}
		}
		return position(source);
	}

	/** The tag whose name, or whose attribute, starts after `before`; null when that is not certain. */
	static function tagAt(before:String, name:String, assigned:Bool):Null<String> {
		if (StringTools.endsWith(before, "<")) {
			return name;
		}
		final opened = before.substr(before.lastIndexOf("<") + 1);
		return assigned
			&& opened != before
			&& NAME.match(opened)
			&& ~/\s$/.match(opened)
			&& StringTools.replace(opened, "=>", "").indexOf(">") < 0 ? NAME.matched(0) : null;
	}

	/** Whether the text after `before` is in a comment; a comment's start in a string counts too, so then no line is given. */
	static function inComment(before:String):Bool {
		return before.lastIndexOf("/*") > before.lastIndexOf("*/") || before.substr(before.lastIndexOf("\n") + 1).indexOf("//") >= 0;
	}

	/** The `@:jsRequire` of `name` in the TypeScript file `request`, or of the file when none has the name; its line only when it is the only one. */
	static function externPosition(context:ProjectContext, request:String, name:String):Null<SourcePosition> {
		final found:Array<{name:Null<String>, path:String, line:Int}> = [];
		for (input in ProjectContract.array(context.effectiveInputs, "files", "effective inputs")) {
			final path = ProjectContract.string(input, "path", "effective input");
			if (!StringTools.endsWith(path, ".hx")) {
				continue;
			}
			final parts = read(context, path).split("@:jsRequire(\"" + request + "\"");
			for (index in 1...parts.length) {
				final export = ~/^\s*,\s*"([^"]*)"/;
				found.push({name: export.match(parts[index]) ? export.matched(1) : null, path: path, line: parts.slice(0, index).join("").split("\n").length});
			}
		}
		final named = found.filter(place -> place.name == name);
		final places = named.length > 0 ? named : found;
		return if (places.length == 0 || Lambda.exists(places, place -> place.path != places[0].path)) {
			null;
		} else {
			position(places[0].path, places.length == 1 ? places[0].line : null);
		}
	}

	/**
		The place of an import of `request` in the project's own code: `file`
		is one that `copy` put in the folder that is bundled, or the TSX that
		Genes wrote for a Haxe module, whose import comes from a `@:jsRequire`.
	**/
	public static function importPosition(context:ProjectContext, file:String, request:String):Null<SourcePosition> {
		if (!StringTools.startsWith(file, DIRECTORY + "/")) {
			return externPosition(context, request, "");
		}
		final path = file.substr(DIRECTORY.length + 1);
		// The request as written, in quotes, stands once in most files, and `import.meta.url` without them; else the file alone.
		final text = read(context, path);
		final parts = ~/["'`]/g.split(text);
		final quoted = [
			for (index in 1...parts.length)
				if (parts[index] == request) parts.slice(0, index).join("")
		];
		final before = quoted.length == 0 ? text.split(request).slice(0, -1) : quoted;
		return position(path, before.length == 1 ? before[0].split("\n").length : null);
	}

	/** A failure with each error at its place. */
	public static function failure(code:String, title:String, errors:Array<HaxeError>, fixes:Array<String>, entryPath:Null<String>,
			paths:MachinePaths):CliFailure {
		final lines = [
			for (error in errors) {
				final place = error.position;
				[place == null ? error.message : place.label() + ": " + error.message].concat([for (note in error.notes) "  " + note.message]).join("\n");
			}
		];
		return new CliFailure(code, title + "\n" + lines.join("\n"), 5, "asset-build", entryPath, fixes, null, errors, paths);
	}

	static function position(path:String, ?line:Int, ?column:Int):SourcePosition {
		return new SourcePosition(path, path, SourceOrigin.Project, line, column);
	}

	static function read(context:ProjectContext, path:String):String {
		return ProjectFiles.read(context.bootstrap.root, path, "Haxe file", "asset-build").toString("utf8");
	}

	static function number(text:String):Int {
		return Std.parseInt(text) ?? 0;
	}

	public static function ensureDirectory(path:String):Void {
		if (!Fs.existsSync(path)) {
			ensureDirectory(Path.dirname(path));
			Fs.mkdirSync(path, 0x1c0);
		}
	}
}
