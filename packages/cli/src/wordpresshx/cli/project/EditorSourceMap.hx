package wordpresshx.cli.project;

import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CanonicalJson;
import wordpresshx.cli.SourceMapData;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;

/**
	The source map of a published editor or view script, which leads from the
	minified JavaScript to the Haxe line.

	Two tools write a map each: Genes for every TSX file that it makes from
	Haxe, and the bundler for the script that it makes from the TSX. wphx
	joins them. The bundler could, through Babel, but it then changes the
	paths of files outside the folder that it bundles; and `wphx dev` could
	not use a bundle again after a save that only moved lines, because the
	bundle would hold the old ones (LastEditorBundles).

	The map names every file so that it is the same on each computer:

	- `wphx://<slug>/<path>`: a file of the project, by its path from the
	  project root;
	- `wphx://_packages/<package>/<path>`: a file of an npm package;
	- `wphx://_sdk/<path>`: a file of WordPressHx, Genes or Haxe.

	No slug starts with `_`, so a plugin called `sdk` keeps its own names.

	Code without a known place has no origin: the bundler's own, and a piece
	of TSX that Genes gave none. The map has no source
	text. Its field `x_wordpresshx`, which other tools ignore, tells what
	ScriptTrace needs to know that a map is the right one: the plugin, the
	script's path in it, and the version of the script's bytes, which
	WordPress puts into its address.
**/
class EditorSourceMap {
	/** The field of wphx in the map; the format reserves names that start with `x_`. */
	public static inline final FIELD = "x_wordpresshx";

	/** The start of a project file's name, before the plugin's slug. */
	public static inline final SCHEME = "wphx://";

	public static inline final PACKAGES = SCHEME + "_packages/";
	public static inline final SDK = SCHEME + "_sdk/";

	/** The end of the name of a folder with the maps of a build. */
	static inline final FOLDER = "-source-maps";

	static inline final MAP = ".map";
	static inline final CLASS_PATH = "haxe://classpath/";
	static final BUNDLER_NAME = ~/^webpack:\/\/(?:@[^\/]+\/)?[^\/]*\/(?:\.\/)?/;

	/** Where the maps of a build are, from the distribution root. */
	public static function folder(slug:String):String {
		return slug + FOLDER;
	}

	public static function isFolder(name:String):Bool {
		return StringTools.endsWith(name, FOLDER);
	}

	/**
		Read the maps that Genes wrote below `tsxRoot`, by the path of their
		TSX file, and delete them, so that Babel does not join them and they
		are no input of the bundle.
	**/
	public static function take(tsxRoot:String):Map<String, SourceMapData> {
		final maps:Map<String, SourceMapData> = [];
		takeBelow(tsxRoot, "", maps);
		return maps;
	}

	static function takeBelow(root:String, relative:String, maps:Map<String, SourceMapData>):Void {
		for (name in Fs.readdirSync(Path.join(root, relative))) {
			final child = relative == "" ? name : relative + "/" + name;
			final path = Path.join(root, child);
			if (Fs.lstatSync(path).isDirectory()) {
				takeBelow(root, child, maps);
			} else if (StringTools.endsWith(name, MAP)) {
				maps.set(child.substr(0, child.length - MAP.length), SourceMapData.parse(Fs.readFileSync(path, "utf8"), "Genes's source map", "WPHX2002"));
				Fs.unlinkSync(path);
			}
		}
	}

	/**
		The map of `script`, whose bytes have the version `version`: `bundle`
		is the bundler's map, and `tsx` has the maps of the folder `tsxRoot`
		that it bundled.
	**/
	public static function join(context:ProjectContext, slug:String, script:String, version:String, bundle:String, tsx:Map<String, SourceMapData>,
			tsxRoot:String):String {
		final outer = SourceMapData.parse(bundle, "the bundler's source map", "WPHX3503");
		final project = SCHEME + slug + "/";
		final sources:Array<String> = [];
		final places:Map<String, Int> = [];
		final place = (name:String) -> {
			final known = places.get(name);
			if (known != null) {
				return known;
			}
			places.set(name, sources.length);
			return sources.push(name) - 1;
		};
		// For each file of the bundler's map, the TSX map that leads on to Haxe, or the file's own name.
		// The bundler writes a zero before each `#` of a path.
		final files = [
			for (source in outer.sources)
				BUNDLER_NAME.replace(StringTools.replace(source, String.fromCharCode(0), ""), "")
		];
		final inner = [for (file in files) tsx.get(file)];
		final names = [for (file in files) name(project, file)];
		final haxe = [
			for (index in 0...files.length) {
				final map = inner[index];
				map == null ? [] : [
					for (source in map.sources)
						haxeName(context, project, tsxRoot, files[index], source)
				];
			}
		];
		final lines = [
			for (segments in outer.lines) [
				for (segment in segments) {
					final origin = segment.origin;
					if (origin == null) {
						segment;
					} else {
						final map = inner[origin.source];
						final found = map == null ? origin : map.find(origin.line, origin.column);
						final name = found == null ? null : map == null ? names[origin.source] : haxe[origin.source][found.source];
						{
							column: segment.column,
							origin: found == null || name == null ? null : {
								source: place(name),
								line: found.line,
								column: found.column,
								name: origin.name
							}};
					}
				}
			]
		];
		return CanonicalJson.encode(OwnershipJson.object([
			"version" => 3,
			"file" => Path.basename(script),
			"sources" => sources,
			"names" => outer.names,
			"mappings" => new SourceMapData(sources, outer.names, lines).encode(),
			FIELD => OwnershipJson.object(["plugin" => slug, "script" => script, "version" => version])
		])) + "\n";
	}

	/** The name of a file that has no map of its own, or null for the bundler's own code and any name that is none of these. */
	static function name(project:String, file:String):Null<String> {
		final packages = "node_modules/";
		final installed = file.lastIndexOf(packages);
		final linked = ProjectPackages.DIRECTORY + "/";
		final own = ProjectTypeScript.DIRECTORY + "/";
		return if (installed >= 0) {
			PACKAGES + file.substr(installed + packages.length);
		} else if (StringTools.startsWith(file, linked)) {
			PACKAGES + file.substr(linked.length);
		} else if (StringTools.startsWith(file, own)) {
			project + file.substr(own.length);
		} else if (~/^[A-Za-z0-9_][A-Za-z0-9_.\/-]*\.(?:js|jsx|ts|tsx)$/.match(file)) {
			SDK + file;
		} else {
			null;
		};
	}

	/** The name of a Haxe file: Genes gives a file of the project by its path from the map, and any other by its path on the class path. */
	static function haxeName(context:ProjectContext, project:String, tsxRoot:String, file:String, source:String):String {
		if (StringTools.startsWith(source, CLASS_PATH)) {
			return SDK + source.substr(CLASS_PATH.length);
		}
		final path = Path.relative(context.bootstrap.root, Path.resolve(tsxRoot, Path.dirname(file), source)).split("\\").join("/");
		if (Lambda.exists(context.bootstrap.sourceRoots, root -> StringTools.startsWith(path, root + "/"))) {
			return project + path;
		}
		return SDK + Path.basename(path);
	}
}
