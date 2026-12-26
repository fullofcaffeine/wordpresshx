package wordpresshx.cli.project.development;

import haxe.Exception;
import js.lib.Error;
import js.node.Buffer;
import js.node.Path;
import wordpresshx.cli.Content;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.LixHaxeBinary;
import wordpresshx.cli.project.ProjectContext;
import wordpresshx.cli.project.ProjectContract;
import wordpresshx.cli.project.ProjectFiles;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.project.development.HaxeLineComments.HaxeCommentScan;

/**
	The identity of a project's effective inputs with the text of line
	comments left out, so that `wphx dev` can see that a save changed only
	that text and that the live generation is already what the save builds
	(DevEngine).

	It is the effective-input document without its fingerprint, in which
	each Haxe source file that HaxeLineComments can scan stands for the
	digest of its text without line comments. Every other input stands for
	its own bytes, as in the fingerprint, and so does a Haxe file that the
	scan cannot classify (among them every file that could hold inline
	markup, or type parameters), unless its text could hold a macro
	(below). Two projects with the same identity give every compile the
	same tokens at the same lines and columns. That is all that the
	compiles read of these files (wordpresshx-sdk-plan.6.48 has the audit):

	- WordPress.hx reads source files to turn a position into a line and
	  column (sourceLocation), orders a class's fields by position, and
	  reads the names of the editor and markup packages' types for its
	  stand-in classes with each line's text from its first `//` left out
	  (stubPackage);
	- reflaxe.php (the markup compile) reads and digests the raw text of
	  every file it compiles, and records byte ranges, but only in its range
	  maps and artifact manifest. wphx publishes neither, and takes only the
	  lines from the maps (PhpOrigins); the PHP it prints holds no position;
	- Genes (the editor compile) reads raw text only for the source text in
	  source maps, incremental module requests and its compile-server
	  guards, none of which the editor compile uses. The source maps that
	  wphx publishes (EditorSourceMap) have the lines and columns of tokens
	  and no text;
	- a project macro could read anything, so a project with one gives no
	  identity: a Haxe file with the `macro` keyword, a build-macro metadata
	  entry or `MacroType` (in the raw text of a file the scan refuses), a string that the
	  markup parser reads (`@:markup "..."`, `BrowserHxx.lower("...")`),
	  whose escapes could hide either, or a file that the
	  scan cannot classify and whose text holds one of them or `#if` (it
	  might hold `#if macro`). The bootstrap HXML, which could add one, is
	  checked byte for byte against what wphx writes before every compile
	  (ScaffoldProjection), and its bytes are in the identity;
	- the markup parser (tink_hxx) splices the raw text of a file that
	  markup imports (`{import "file"}`), comments included, and browser HXX
	  admits it; so a project with a `.hx` or `.hxx` file whose text could
	  import one gives no identity either.

	The scan mirrors the lexer of one Haxe version
	(HaxeLineComments.AUDITED_HAXE), so each compile that reads the
	project's source must run that version, or there is no identity:

	- the typing compile, the settings check and the private PHP compile
	  run `haxe` from PATH in the project root, or in a work folder with a
	  copy of its `.haxerc` (PluginPrivateRuntimeCompiler), or the compile
	  server that it starts there. Before each build, `wphx doctor` refuses
	  a `haxe` that reports another version than the project lock, and so
	  does ManagedCompiler for the server; through the Lix shim, the version
	  is the one the project's `.haxerc` names. Both must be the audited one;
	- the markup compile (PluginMarkupCompiler) runs the Lix shim in the
	  SDK's packages/hxx, and the editor compile (PluginEditorBuild), unless
	  it goes through the compile server, in its packages/gutenberg: the
	  `.haxerc` that the shim reads in each must name the audited version.

	One limit: the typing compile runs in the project root, which Haxe
	searches as a class path, so a macro module outside the source and test
	roots (not an effective input) is not seen here. wphx dev does not watch
	such a module either (wordpresshx-sdk-plan.6.49).
**/
class CommentBlindInputs {
	/**
		What this process found in each Haxe or markup file it has read, by
		the kind of check and the SHA-256 of the file's bytes
		(`<kind>:<sha256>`); it depends on those two only.
	**/
	static final scans:Map<String, ScanSummary> = [];

	/**
		The identity of `context`'s effective inputs, or null when a save that
		changes only line comments must still be built: a compile of the
		project could run a Haxe other than the one the scan mirrors (`sdk` is
		the SDK checkout of the markup and editor compiles,
		PluginEditorBuild.exposedSdk, or null), the project has a macro or
		markup that imports a file, an input cannot be read, or a file no
		longer holds the bytes the effective inputs recorded (it changed
		again since they were read).
	**/
	public static function identity(context:ProjectContext, sdk:Null<String>):Null<String> {
		try {
			final result = auditedHaxe(context, sdk) ? compute(context) : null;
			forgetOthers(context);
			return result;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/** Whether every Haxe that compiles the project's source is the one the scan mirrors (the class comment). */
	static function auditedHaxe(context:ProjectContext, sdk:Null<String>):Bool {
		final audited = HaxeLineComments.AUDITED_HAXE;
		if (LixHaxeBinary.lockedVersion(context) != audited) {
			return false;
		}
		final directories = [context.bootstrap.root];
		if (sdk != null) {
			directories.push(Path.join(sdk, "packages/hxx"));
			directories.push(Path.join(sdk, "packages/gutenberg"));
		}
		return Lambda.foreach(directories, directory -> LixHaxeBinary.configuredVersion(directory) == audited);
	}

	static function compute(context:ProjectContext):Null<String> {
		final root = context.bootstrap.root;
		final classRoots = [
			for (path in context.bootstrap.sourceRoots.concat(context.bootstrap.testRoots))
				path + "/"
		];
		final fields:Array<JsonField> = [];
		for (field in objectFields(context.effectiveInputs)) {
			if (field.name == "fingerprint") {
				continue;
			}
			if (field.name != "files") {
				fields.push(field);
				continue;
			}
			final files:Array<JsonValue> = [];
			for (file in arrayValues(field.value)) {
				final path = ProjectContract.string(file, "path", "effective input");
				final role = ProjectContract.string(file, "role", "effective input");
				final sha256 = ProjectContract.string(file, "sha256", "effective input");
				if (!StringTools.endsWith(path, ".hx") && !StringTools.endsWith(path, ".hxx")) {
					files.push(file);
					continue;
				}
				final kind = if (!StringTools.endsWith(path, ".hx")) {
					CheckForImports;
				} else if (role == "haxe-source" && belowRoot(path, classRoots)) {
					ScanForComments;
				} else {
					CheckForMacros;
				};
				final summary = summaryOf(root, path, sha256, kind);
				if (summary.noIdentity) {
					return null;
				}
				final stripped = summary.withoutLineComments;
				if (stripped == null) {
					// Not scanned, or the scan cannot classify it (and it could hold no macro): it stands for its bytes.
					files.push(file);
					continue;
				}
				files.push(ObjectValue([
					for (entry in objectFields(file))
						if (entry.name != "sha256" && entry.name != "byteLength") entry
				].concat([{name: "withoutLineCommentsSha256", value: StringValue(stripped)}])));
			}
			fields.push({name: "files", value: ArrayValue(files)});
		}
		return OwnershipJson.digestValue(ObjectValue(fields));
	}

	/** What the file at `path`, whose bytes must have the SHA-256 `sha256`, gives the identity under the check `kind`. */
	static function summaryOf(root:String, path:String, sha256:String, kind:ScanKind):ScanSummary {
		// The same bytes give another summary under another check: a .hxx file is not checked for macros.
		final key = kind + ":" + sha256;
		final known = scans.get(key);
		if (known != null) {
			return known;
		}
		final bytes = read(root, path, sha256);
		final source = bytes.toString("utf8");
		final imports = HaxeLineComments.importsMarkup(source);
		// Node replaces bytes that are not UTF-8 with U+FFFD, and Haxe refuses such a file: never scan the replacement.
		final summary:ScanSummary = if (kind == CheckForImports) {
			{withoutLineComments: null, noIdentity: imports};
		} else if (kind == CheckForMacros) {
			{withoutLineComments: null, noIdentity: imports || HaxeLineComments.mayHoldMacro(source)};
		} else if (Buffer.compareBuffers(Buffer.from(source, "utf8"), bytes) != 0) {
			{withoutLineComments: null, noIdentity: true};
		} else {
			switch HaxeLineComments.scan(source) {
				case Scanned(text, macros): {withoutLineComments: Content.digest(text), noIdentity: macros || imports};
				// An unclassified file may hold a macro (`#if macro`) where the scan stopped: count it as one if its text could.
				case Unclassified(_): {withoutLineComments: null, noIdentity: imports || HaxeLineComments.mayHoldMacro(source)};
			};
		};
		scans.set(key, summary);
		return summary;
	}

	/** The bytes of an effective input, which must still be those the effective inputs recorded. */
	static function read(root:String, path:String, sha256:String):Buffer {
		final bytes = ProjectFiles.read(root, path, "effective input", "watching");
		if (OwnershipJson.digest(bytes) != sha256) {
			throw new Exception(path + " changed since the effective inputs were read");
		}
		return bytes;
	}

	/** Whether `path` is below one of the class path `roots`. */
	static function belowRoot(path:String, roots:Array<String>):Bool {
		return Lambda.exists(roots, root -> StringTools.startsWith(path, root));
	}

	/** Keep the scans of the files `context` has, so that the map does not grow with every save, also while the project has no identity. */
	static function forgetOthers(context:ProjectContext):Void {
		final current:Map<String, Bool> = [];
		for (file in arrayValues(ProjectContract.field(context.effectiveInputs, "files", "effective inputs"))) {
			current.set(ProjectContract.string(file, "sha256", "effective input"), true);
		}
		for (key in [for (key in scans.keys()) key]) {
			if (!current.exists(key.substr(key.indexOf(":") + 1))) {
				scans.remove(key);
			}
		}
	}

	static function objectFields(value:JsonValue):Array<JsonField> {
		return switch value {
			case ObjectValue(fields): fields;
			case _: throw new Exception("effective inputs: an object was expected");
		};
	}

	static function arrayValues(value:JsonValue):Array<JsonValue> {
		return switch value {
			case ArrayValue(values): values;
			case _: throw new Exception("effective inputs: an array was expected");
		};
	}
}

/** What CommentBlindInputs checks in a Haxe or markup file. */
private enum abstract ScanKind(String) to String {
	/** A Haxe source below a class path root: its line comments are found (HaxeLineComments.scan), and its macros and markup imports. */
	final ScanForComments = "scan";

	/** Another `.hx` file, which Haxe could still load through the project root: whether it could hold a macro or import markup. */
	final CheckForMacros = "hx";

	/** A `.hxx` file: whether it could import markup. */
	final CheckForImports = "hxx";
}

private typedef ScanSummary = {
	/** SHA-256 of the file's text without line comments, or null when the scan could not classify it. */
	final withoutLineComments:Null<String>;

	/**
		Whether a project with this file has no identity: the file declares,
		applies or calls a macro, or could (the scan could not classify it,
		or Haxe refuses its bytes), or its text could import markup.
	**/
	final noIdentity:Bool;
}
