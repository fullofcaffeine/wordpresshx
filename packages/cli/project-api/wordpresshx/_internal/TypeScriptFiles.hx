package wordpresshx._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import sys.FileSystem;
import wordpresshx.plan.PluginPlanRules;

/**
	The TypeScript files that a project's browser code uses through
	`@:jsRequire`, such as a React component in a `.tsx` file.

	Genes writes the text of `@:jsRequire` into the import as it is, in every
	module that uses the extern, so a path such as `./StarRating` would mean
	another file in each of them. A project's file is therefore named by its
	path from the project root, as a block's `style` is:
	`@:jsRequire("src/typed/news/editor/StarRating.tsx", "StarRating")`.
	wphx gives the bundler and TypeScript the files under those paths
	(ProjectTypeScript).
**/
@:access(wordpresshx.WordPress)
final class TypeScriptFiles {
	/** The name of an npm package, and a file of it or not. **/
	static final PACKAGE = ~/^(?:@[a-z0-9~-][a-z0-9._~-]*\/)?[a-z0-9~-][a-z0-9._~-]*(?:\/[^!]*)?$/i;

	/**
		Check each `@:jsRequire` in the project's source roots, after typing:
		it names a `.ts` or `.tsx` file of a source root that exists, or an
		npm package, which wphx looks up when it bundles the code
		(ProjectPackages). A JavaScript file of this machine, named by
		its absolute path, also through a loader named so (`!!/loader!/file`),
		is left to the bundler: `test-dev-bundle-reuse.py` changes such files
		while `wphx dev` runs.
	**/
	public static function check():Void {
		final root = Context.definedValue("wordpress-hx-project-root");
		if (root == null || WordPress.isDisplayRequest()) {
			return;
		}
		final sourceRoots = [
			for (path in (Context.definedValue("wordpress-hx-source-roots") ?? "").split(","))
				fromRoot(WordPress.portablePath(path), root)
		];
		Context.onAfterTyping(types -> {
			for (type in types) {
				switch type {
					case TClassDecl(_.get() => owner):
						final file = fromRoot(WordPress.portablePath(Context.getPosInfos(owner.pos).file), root);
						if (PluginPlanRules.inSourceRoot(file, sourceRoots)) {
							// The other check of the project's typed classes.
							RestCallMacros.refuseUnused(owner);
							for (meta in [owner.meta].concat([for (field in owner.statics.get()) field.meta])) {
								for (entry in meta.extract(":jsRequire")) {
									checkEntry(entry, file, root, sourceRoots);
								}
							}
						}
					case _:
				}
			}
		});
	}

	static function checkEntry(entry:MetadataEntry, declaringFile:String, root:String, sourceRoots:Array<String>):Void {
		final parameter = entry.params == null ? null : entry.params[0];
		final request = switch parameter {
			case {expr: EConst(CString(text, _))}: text;
			case _: return;
		};
		final position = parameter.pos;
		if (~/^(?:!*(?:\/|[A-Za-z]:[\/\\])[^!]*)+$/.match(request)) {
			return;
		}
		final problem = "`@:jsRequire` names `" + PluginError.quote(request) + "`, ";
		final example = suggestion(request, declaringFile, root);
		if (StringTools.startsWith(request, ".")) {
			PluginErrors.TypeScriptFile.report(problem + "a path that means another file in each module that uses it", example, position);
		} else if (PluginPlanRules.inSourceRoot(request, sourceRoots)
			|| ~/\.tsx?$/.match(request)
			|| WordPress.projectFile(request, root)) {
			if (!PluginPlanRules.inSourceRoot(request, sourceRoots)
				|| !PluginPlanRules.validSourcePath(request)
				|| !isTypeScript(request)) {
				PluginErrors.TypeScriptFile.report(problem + "which is not a `.ts` or `.tsx` file in the source "
					+ (sourceRoots.length == 1 ? "root " : "roots ") + "`" + sourceRoots.join("`, `") + "`",
					example, position);
			} else if (!WordPress.projectFile(request, root)) {
				final named = WordPress.namedOnDisk(request, root);
				if (named == null) {
					PluginErrors.TypeScriptFile.report(problem + "which is not a file", example, position);
				} else {
					PluginErrors.PathLetterCase.report(problem + "which is named `" + PluginError.quote(named) + "` on disk", PluginError.quote(named),
						position);
				}
			}
		} else if (!PACKAGE.match(request)) {
			PluginErrors.NpmPackage.report(problem + "which is neither a file nor an npm package", position);
		}
	}

	static function isTypeScript(path:String):Bool {
		return ~/\.tsx?$/.match(path) && !StringTools.endsWith(path, ".d.ts");
	}

	/** The file that `request` most likely means: one beside the extern with that name, or nearly, else where the author could put it. */
	static function suggestion(request:String, declaringFile:String, root:String):String {
		final name = ~/\.[jt]sx?$/.replace(Path.withoutDirectory(request), "");
		final directory = Path.directory(declaringFile);
		final beside = [
			for (file in FileSystem.readDirectory(Path.join([root, directory])))
				if (isTypeScript(file)) file
		];
		final names = [for (file in beside) Path.withoutExtension(file)];
		final close = names.length == 0 ? null : PluginError.misspelled(name, names);
		return directory + "/" + (close == null ? ~/[^A-Za-z0-9_-]/g.replace(name, "") + ".tsx" : beside[names.indexOf(close)]);
	}

	/** `path` from the project root, which the editor compile names by its absolute path and an editor's configuration as `.`. A build names the SDK's own files relative to the SDK, where it runs. */
	static function fromRoot(path:String, root:String):String {
		final prefix = WordPress.portablePath(root) + "/";
		return StringTools.startsWith(path,
			prefix) ? path.substr(prefix.length) : Path.isAbsolute(root) ? WordPress.portablePath(FileSystem.absolutePath(path)) : path;
	}
}
#end
