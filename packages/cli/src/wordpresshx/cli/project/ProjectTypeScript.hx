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
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonValue;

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
	static final NOT_FOUND = ~/^TS(?:2307|2882|7016): /;

	/** TypeScript's errors for the name of a type that is not declared, which Genes writes only for a type of a package. */
	static final UNDECLARED = ~/^TS(?:2304|2694): /;

	/** An import that the bundler refused: `["<file from the project root>","<request>"]`. */
	static final REFUSED = ~/wphx-project-import (\["(?:[^"\\]|\\.)*","(?:[^"\\]|\\.)*"\])/;

	static inline final IMPORT_FIX = "Import only `react`, the `@wordpress/...` packages that WordPress loads as scripts, and the project's own `.ts` and `.tsx` files: wphx bundles no other npm package yet. "
		+ "Put CSS in the stylesheet that the block's `style` names.";
	static inline final COMPONENT_FIX = "Make the two agree: correct the Haxe type beside the `@:jsRequire`, the code that uses it, or the TypeScript file.";
	static inline final FILE_FIX = "Correct the TypeScript file; wphx checks it with TypeScript's `strict` rules.";

	/** Copy the project's TypeScript files into the folder that is bundled; whether there are any. */
	public static function copy(context:ProjectContext, tsxRoot:String):Bool {
		final files = [
			for (file in ProjectContract.array(context.effectiveInputs, "files", "effective inputs"))
				if (ProjectContract.string(file, "role",
					"effective input") == EffectiveInputs.TYPESCRIPT_ROLE) ProjectContract.string(file, "path", "effective input")
		];
		for (file in files) {
			final target = Path.join(tsxRoot, DIRECTORY, file);
			ensureDirectory(Path.dirname(target));
			Fs.writeFileSync(target, ProjectFiles.read(context.bootstrap.root, file, "TypeScript file", "asset-build"));
		}
		return files.length > 0;
	}

	/**
		Check `entry`, a script's generated TSX, and every file that it
		imports. Call it before the folder has its link to the bundler's
		packages: TypeScript then finds React and `@wordpress/element`, whose
		types every install of the bundler has, and no package that is there
		only because the bundler or the repository's own checks use it.
		WordPress's other packages have no types here, as those are not
		in every install, and so TypeScript can miss a type of theirs that
		the generated code names (`concerns`).
	**/
	public static function check(context:ProjectContext, tooling:String, tsxRoot:String, entry:String, entryPath:Null<String>, paths:MachinePaths):Void {
		final packages = Path.join(tooling, "node_modules");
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
				"paths" => ProjectJson.object([
					"react" => [Path.join(packages, "@types/react")],
					"react/*" => [Path.join(packages, "@types/react/*")],
					"@wordpress/element" => [Path.join(packages, "@wordpress/element")],
					"*" => ["./" + DIRECTORY + "/*"]
				])
			]),
			"files" => [entry, MODULES]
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
				concerned = own || concerns(context, tsxRoot, file, message);
				if (!concerned) {
					continue;
				}
				errors.push(new HaxeError(own ? position(file.substr(DIRECTORY.length + 1), lineNumber,
					column) : haxePosition(context, tsxRoot, file, lineNumber, column), message));
				final fix = NOT_FOUND.match(message) ? IMPORT_FIX : own ? FILE_FIX : COMPONENT_FIX;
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
					"Install the bundler again: bash packages/gutenberg/scripts/install-build-tooling.sh in the WordPressHx checkout."
				], null, null, paths);
		}
		throw failure("the project's TypeScript and its Haxe code do not agree:", errors, fixes, entryPath, paths);
	}

	/**
		Whether an error in the TSX that Genes wrote is about the project's
		TypeScript: the module imports such a file, and the error is not that
		a type has no declaration here, as those of WordPress's packages.
	**/
	static function concerns(context:ProjectContext, tsxRoot:String, file:String, message:String):Bool {
		final generated = Fs.readFileSync(Path.join(tsxRoot, file)).toString("utf8");
		return !UNDECLARED.match(message)
			&& Lambda.exists(context.bootstrap.sourceRoots, root -> generated.indexOf(" from \"" + root + "/") >= 0);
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
		The imports that the bundler refused in the project's TypeScript files
		(ProjectImportReport in webpack.config.cjs), from its output: those that
		TypeScript did not check, such as one after `@ts-ignore`, and a
		WordPress package that WordPress has no script for. Null when there are none.
	**/
	public static function refusedImports(context:ProjectContext, output:String, entryPath:Null<String>, paths:MachinePaths):Null<CliFailure> {
		final errors:Array<HaxeError> = [];
		final seen:Array<String> = [];
		for (line in output.split("\n")) {
			if (!REFUSED.match(line) || seen.indexOf(REFUSED.matched(1)) >= 0) {
				continue;
			}
			seen.push(REFUSED.matched(1));
			switch JsonParser.parse(REFUSED.matched(1)) {
				case ArrayValue([StringValue(file), StringValue(request)]):
					// The request as written, in quotes, stands once in most files; else the file alone.
					final parts = ~/["'`]/g.split(read(context, file));
					final at = [for (index in 1...parts.length) if (parts[index] == request) index];
					final line = at.length == 1 ? parts.slice(0, at[0]).join("").split("\n").length : null;
					errors.push(new HaxeError(position(file, line),
						"`" + request + "` is not a script that WordPress loads or a TypeScript file of the project, and wphx does not bundle it"));
				case _:
			}
		}
		return errors.length == 0 ? null : failure("the project's TypeScript imports code that wphx does not bundle:", errors, [IMPORT_FIX], entryPath, paths);
	}

	static function failure(title:String, errors:Array<HaxeError>, fixes:Array<String>, entryPath:Null<String>, paths:MachinePaths):CliFailure {
		final lines = [
			for (error in errors) {
				final place = error.position;
				[place == null ? error.message : place.label() + ": " + error.message].concat([for (note in error.notes) "  " + note.message]).join("\n");
			}
		];
		return new CliFailure("WPHX3509", title + "\n" + lines.join("\n"), 6, "asset-build", entryPath, fixes, null, errors, paths);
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

	static function ensureDirectory(path:String):Void {
		if (!Fs.existsSync(path)) {
			ensureDirectory(Path.dirname(path));
			Fs.mkdirSync(path, 0x1c0);
		}
	}
}
