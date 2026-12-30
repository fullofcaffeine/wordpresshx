package wordpresshx.cli.project;

import haxe.Exception;
import js.node.Fs;
import js.node.Path;
import js.node.fs.Stats;
import wordpresshx.cli.Content;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.project.ProjectPackages.PackageEntry;

/** What one `@wordpress/scripts` build wrote: the script, its source map, which leads to the TSX files, its dependency file, and the report on its npm packages. */
typedef EditorBundle = {
	final chunks:Map<String, EditorChunk>;
	final packages:Array<PackageEntry>;
}

/** A script and the two files emitted with it, cached together with the rest of the same build. */
typedef EditorChunk = {
	final script:String;
	final map:String;
	final asset:String;
}

/**
	The last bundle of each editor script of a `wphx dev` compile server
	session, so that a save that leaves everything a bundle is made of as it
	was does not run webpack again (PluginEditorBuild.bundlePart). The
	bundles are in memory and go with the session (CompileServerSession), so
	no other wphx, project or command sees them. The session also keeps the
	paths, the environment and the arguments of its bundles the same.

	A bundle is used again only when all of these are as they were when it
	was made:

	- the content of each file of the script's folder: the TSX that the
	  editor compile of this build wrote, without Genes's source maps, which
	  hold the lines of the Haxe code, the bundler's `package.json` beside
	  it, and the project's `package-lock.json` when it has npm packages that
	  the bundle may use (`key`);
	- the content of the bundler's lock file and of npm's record of the
	  installed packages, and the Node that runs the bundler (`key`);
	- each file outside that folder that webpack read, or looked for and did
	  not find, and the files of the bundler: those that its main process
	  loaded, its configuration, Terser and all of `@wordpress/scripts`. The
	  bundler lists them (WordPressHxBundleInputs in
	  packages/gutenberg/build-tooling/webpack.config.cjs), so a file that
	  the generated code imports from elsewhere counts too. They are about
	  2,700 files, too many to read on every save, so each is compared by its
	  size, times and inode (`state`). The system sets the change time
	  (ctime) on every write and rename, and a program cannot choose it, so
	  a file with other content never passes; one that was only touched
	  makes the bundler run again.

	A file of an installed package that the bundler reads without loading it
	in its main process, or loads as an ES module, stands only for npm's record, which an `npm` install
	changes and an edit by hand does not.

	Which file the author saved plays no part. When one of these cannot be
	read, or may have changed while the bundler ran, the bundler runs again;
	so it does when it gives no list, because it could not be complete.
**/
class LastEditorBundles {
	/** A file changed this shortly before the bundler started, or later, may have been read before the change. */
	static inline final SETTLED_MS = 1000;

	static final INSTALLED = ["package-lock.json", "node_modules/.package-lock.json"];

	final kept:Map<String, KeptBundle> = [];

	public function new() {}

	/** The digest of the folder that is bundled and of the installed bundler, or null when it cannot be told. */
	public static function key(source:String, tooling:String):Null<String> {
		try {
			final node = Fs.realpathSync(NodeGlobals.process().execPath);
			final parts = [tooling, node, state(node)];
			for (name in INSTALLED) {
				parts.push(OwnershipJson.digest(Fs.readFileSync(Path.join(tooling, name))));
			}
			addTree(source, "", parts);
			return Content.digest(parts.join("\n"));
		} catch (_:Exception) {
			return null;
		}
	}

	/** The last bundle of `script`, if it was made under `key` and every other file it was made of is as it was. */
	public function find(script:String, key:Null<String>):Null<EditorBundle> {
		final last = kept.get(script);
		if (last == null || key == null || last.key != key) {
			return null;
		}
		try {
			return Lambda.foreach(last.inputs, input -> state(input.path) == input.state) ? last.bundle : null;
		} catch (_:Exception) {
			return null;
		}
	}

	/** Keep `bundle`, which the bundler started to make at `startedAt`, in place of the last one; `listPath` is the bundler's list of the files it read. */
	public function keep(script:String, key:Null<String>, bundle:EditorBundle, listPath:String, startedAt:Float):Void {
		kept.remove(script);
		if (key == null) {
			return;
		}
		try {
			final list = JsonReader.from(JsonParser.parse(Fs.readFileSync(listPath).toString("utf8")), "the bundler's list of inputs", "WPHX3503");
			final inputs:Array<BundleInput> = [];
			for (path in list.strings("read", "WPHX3503")) {
				final stats = statsOf(path);
				// Gone, changed, or in a folder whose entries changed while the bundler ran: what it read may be another file.
				if (stats == null || changedSince(stats, startedAt)) {
					return;
				}
				inputs.push({path: path, state: state(path)});
			}
			for (path in list.strings("missing", "WPHX3503")) {
				final stats = statsOf(path);
				// A folder may be where the bundler looked for a file, as for `import "ms"`; anything else appeared while it ran.
				if (stats != null && (!stats.isDirectory() || changedSince(stats, startedAt))) {
					return;
				}
				inputs.push({path: path, state: state(path)});
			}
			kept.set(script, {key: key, inputs: inputs, bundle: bundle});
		} catch (_:Exception) {}
	}

	/** Add the path and the digest of each file below `directory`; a link stands for its target. */
	static function addTree(directory:String, relative:String, parts:Array<String>):Void {
		final names = Fs.readdirSync(directory);
		names.sort(Content.compareText);
		for (name in names) {
			final path = Path.join(directory, name);
			final child = relative + "/" + name;
			final stats = Fs.lstatSync(path);
			if (stats.isDirectory()) {
				addTree(path, child, parts);
			} else {
				parts.push(child + " " + (stats.isSymbolicLink() ? "link " + Fs.readlinkSync(path) : OwnershipJson.digest(Fs.readFileSync(path))));
			}
		}
	}

	/** What is at `path`: nothing, a directory, whose entries do not count, or a file or link with the size, times and inode it has now. */
	static function state(path:String):String {
		final stats = statsOf(path);
		return if (stats == null) {
			"absent";
		} else if (stats.isDirectory()) {
			"directory";
		} else {
			[
				Std.string(stats.dev),
				Std.string(stats.ino),
				Std.string(stats.mode),
				Std.string(stats.size),
				Std.string(stats.mtime.getTime()),
				Std.string(stats.ctime.getTime())
			].join(" ");
		};
	}

	static function changedSince(stats:Stats, startedAt:Float):Bool {
		return Math.max(stats.mtime.getTime(), stats.ctime.getTime()) >= startedAt - SETTLED_MS;
	}

	static function statsOf(path:String):Null<Stats> {
		return try Fs.lstatSync(path) catch (_:Exception) null;
	}
}

private typedef BundleInput = {
	final path:String;
	final state:String;
}

private typedef KeptBundle = {
	final key:String;
	final inputs:Array<BundleInput>;
	final bundle:EditorBundle;
}
