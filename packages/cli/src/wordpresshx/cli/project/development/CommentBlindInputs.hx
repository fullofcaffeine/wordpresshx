package wordpresshx.cli.project.development;

import haxe.Exception;
import js.lib.Error;
import js.node.Buffer;
import wordpresshx.cli.Content;
import wordpresshx.cli.closedjson.JsonValue;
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
	scan cannot classify, unless its text could hold a macro (below). Two
	projects with the same identity give every compile the same tokens at
	the same lines and columns, also inside inline markup, which the scan
	keeps as it is. That is all that the compiles read of these files
	(wordpresshx-sdk-plan.6.48 has the audit):

	- WordPress.hx reads source files to turn a position into a line and
	  column (sourceLocation), orders a class's fields by position, and
	  reads the names of the editor and markup packages' types for its
	  stand-in classes with each line's text from its first `//` left out
	  (stubPackage);
	- reflaxe.php (the markup compile) reads and digests the raw text of
	  every file it compiles, and records byte ranges, but only in its range
	  maps and artifact manifest, which wphx does not publish; the PHP it
	  prints holds no position;
	- Genes (the editor compile) reads raw text only for source maps,
	  incremental module requests and its compile-server guards, none of
	  which the editor compile uses or publishes; `@wordpress/scripts`
	  writes the bundle's source map apart, and wphx does not publish it;
	- a project macro could read anything, so a project with one gives no
	  identity: a Haxe file with the `macro` keyword, a build-macro metadata
	  entry or `MacroType`, or a file that the scan cannot classify and
	  whose text holds one of them or a `#` (it might hold `#if macro`). The
	  bootstrap HXML, which could add one, is checked byte for byte against
	  what wphx writes before every compile (ScaffoldProjection), and its
	  bytes are in the identity.

	One limit: the typing compile runs in the project root, which Haxe
	searches as a class path, so a macro module outside the source and test
	roots (not an effective input) is not seen here. wphx dev does not watch
	such a module either (wordpresshx-sdk-plan.6.49).
**/
class CommentBlindInputs {
	/** The scan of each Haxe source this process has read, by the SHA-256 of its bytes; a file's scan depends on its bytes only. */
	static final scans:Map<String, ScanSummary> = [];

	/** Text that could make a file the scan cannot classify hold a macro: a `#` (`#if macro`), the `macro` keyword, a build-macro entry, `MacroType`. */
	static final POSSIBLE_MACRO = ~/#|\bmacro\b|@\s*:\s*(?:build|autoBuild|genericBuild)\b|\bMacroType\b/;

	/**
		The identity of `context`'s effective inputs, or null when a save that
		changes only line comments must still be built: the project has a
		macro, an input cannot be read, or a file no longer holds the bytes
		the effective inputs recorded (it changed again since they were
		read).
	**/
	public static function identity(context:ProjectContext):Null<String> {
		try {
			return compute(context);
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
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
				final relative = role == "haxe-source" && StringTools.endsWith(path, ".hx") ? belowRoot(path, classRoots) : null;
				if (relative == null) {
					files.push(file);
					continue;
				}
				final summary = scanOf(root, path, sha256);
				if (summary.macros) {
					return null;
				}
				final stripped = summary.withoutLineComments;
				if (stripped == null) {
					// The scan cannot classify it, and it holds no macro: it stands for its bytes.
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
		forgetOthers(context);
		return OwnershipJson.digestValue(ObjectValue(fields));
	}

	/** The scan of the file at `path`, whose bytes must have the SHA-256 `sha256`. */
	static function scanOf(root:String, path:String, sha256:String):ScanSummary {
		final known = scans.get(sha256);
		if (known != null) {
			return known;
		}
		final bytes = read(root, path, sha256);
		final source = bytes.toString("utf8");
		// Node replaces bytes that are not UTF-8 with U+FFFD, and Haxe refuses such a file: never scan the replacement.
		final summary:ScanSummary = Buffer.compareBuffers(Buffer.from(source, "utf8"),
			bytes) != 0 ? {withoutLineComments: null, macros: true} : switch HaxeLineComments.scan(source) {
				case Scanned(text, macros): {withoutLineComments: Content.digest(text), macros: macros};
				// An unclassified file may hold a macro (`#if macro`) where the scan stopped: count it as one if its text could.
				case Unclassified(_): {withoutLineComments: null, macros: POSSIBLE_MACRO.match(source)};
			};
		scans.set(sha256, summary);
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

	/** `path` below the deepest class path root that holds it (source roots may nest), or null. */
	static function belowRoot(path:String, roots:Array<String>):Null<String> {
		var found:Null<String> = null;
		for (root in roots) {
			if (StringTools.startsWith(path, root) && (found == null || root.length > found.length)) {
				found = root;
			}
		}
		return found == null ? null : path.substr(found.length);
	}

	/** Keep the scans of the files `context` has, so that the map does not grow with every save. */
	static function forgetOthers(context:ProjectContext):Void {
		final current:Map<String, Bool> = [];
		for (file in arrayValues(ProjectContract.field(context.effectiveInputs, "files", "effective inputs"))) {
			current.set(ProjectContract.string(file, "sha256", "effective input"), true);
		}
		for (sha256 in [for (key in scans.keys()) key]) {
			if (!current.exists(sha256)) {
				scans.remove(sha256);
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

private typedef ScanSummary = {
	/** SHA-256 of the file's text without line comments, or null when the scan could not classify it. */
	final withoutLineComments:Null<String>;

	/** Whether the file declares or applies a macro, or could (the scan could not classify it, or Haxe refuses its bytes). */
	final macros:Bool;
}
