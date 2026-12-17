package commentblind;

import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.ProjectBootstrap;
import wordpresshx.cli.project.ProjectContext;
import wordpresshx.cli.project.ProjectJson;
import wordpresshx.cli.project.development.CommentBlindInputs;
import wordpresshx.cli.project.development.HaxeLineComments;

/**
	CommentBlindInputs.identity against hand-written expectations. A
	project with an identity lets `wphx dev` skip a save that changed only
	line comments; a project without one is always built. Each case writes
	a small project (source root `src`, test root `test`, asset root `web`)
	with its `.haxerc` in its own folder, and gives the effective inputs and
	the project lock that `wphx dev` would read. Some cases also write the
	`.haxerc` files of an SDK checkout, whose Lix Haxe compiles markup in
	packages/hxx and editor code in packages/gutenberg.

	Run from packages/cli, with a new empty folder for the projects:

		haxe -lib hxnodejs -cp src -cp test/comment-blind/src -main commentblind.CheckCommentBlindInputs -js <file> && node <file> <folder>
**/
class CheckCommentBlindInputs {
	static var failures = 0;

	/** A Haxe version that the comment scan was never audited against. */
	static inline final OTHER_HAXE = "3.4.7";

	static function main():Void {
		final args = Sys.args();
		if (args.length != 1) {
			Sys.println("usage: node <check.js> <empty folder>");
			Sys.exit(2);
		}
		final folder = Fs.realpathSync(args[0]);
		final audited = HaxeLineComments.AUDITED_HAXE;

		final main = [source("src/app/Main.hx", "class Main {} // first note\n")];

		// A Haxe source that the scan reads: a comment-only change keeps the identity.
		final before = identity(folder, "plain", main, audited, audited, null);
		final after = identity(folder, "plain-comment", [source("src/app/Main.hx", "class Main {} // second, longer note\n")], audited, audited, null);
		check("a project of the audited Haxe has an identity", before != null);
		check("a comment-only change keeps the identity", before != null && before == after);

		// The scan mirrors one Haxe lexer: a project that another Haxe compiles is always built.
		check("a project locked to Haxe " + OTHER_HAXE + " has no identity", identity(folder, "other-lock", main, OTHER_HAXE, audited, null) == null);
		check("a project whose .haxerc names Haxe " + OTHER_HAXE + " has no identity",
			identity(folder, "other-haxerc", main, audited, OTHER_HAXE, null) == null);
		check("a project with an SDK of the audited Haxe has an identity",
			identity(folder, "sdk-audited", main, audited, audited, sdk(folder, "sdk-audited", audited, audited)) == before);
		check("a project whose markup compile runs Haxe " + OTHER_HAXE + " has no identity",
			identity(folder, "sdk-other-markup", main, audited, audited, sdk(folder, "sdk-other-markup", OTHER_HAXE, audited)) == null);
		check("a project whose editor compile runs Haxe " + OTHER_HAXE + " has no identity",
			identity(folder, "sdk-other-editor", main, audited, audited, sdk(folder, "sdk-other-editor", audited, OTHER_HAXE)) == null);

		// An asset .hx file that names a macro: Haxe could load it through the project root.
		final macroText = "class Generated {\n\tpublic static macro function make() return macro 1;\n}\n";
		check("an asset .hx file that names a macro gives no identity",
			identity(folder, "asset-macro", [asset("web/Generated.hx", macroText)], audited, audited, null) == null);

		// A .hxx file is only checked for markup imports, so the same text there is no macro.
		final twinText = "class Twin {\n\tpublic static macro function make() return macro 2;\n}\n";
		check("a .hxx file that names a macro has an identity",
			identity(folder, "markup-alone", [source("src/app/Twin.hxx", twinText)], audited, audited, null) != null);
		// The .hxx file comes first (src before web), and its bytes are the asset's: the asset's macro still counts.
		check("an asset .hx file with the bytes of a .hxx file listed before it still gives no identity",
			identity(folder, "markup-twin", [source("src/app/Twin.hxx", twinText), asset("web/Twin.hx", twinText)], audited, audited, null) == null);

		if (failures > 0) {
			Sys.println(failures + " comment-blind identity check(s) failed");
			Sys.exit(1);
		}
		Sys.println("comment-blind identity checks passed");
	}

	static function source(path:String, text:String):ProjectFile {
		return {path: path, role: "haxe-source", text: text};
	}

	static function asset(path:String, text:String):ProjectFile {
		return {path: path, role: "asset", text: text};
	}

	/**
		The identity of a project in `<folder>/<name>` that holds `files`,
		listed in this order, whose lock names Haxe `lockHaxe` and whose
		`.haxerc` names `haxercHaxe`, with the SDK checkout `sdk` or none.
	**/
	static function identity(folder:String, name:String, files:Array<ProjectFile>, lockHaxe:String, haxercHaxe:String, sdk:Null<String>):Null<String> {
		final root = Path.join(folder, name);
		writeHaxerc(root, haxercHaxe);
		final records:Array<JsonValue> = [];
		for (file in files) {
			final bytes = Buffer.from(file.text, "utf8");
			final absolute = Path.join(root, file.path);
			makeDirectory(Path.dirname(absolute));
			Fs.writeFileSync(absolute, bytes);
			records.push(ObjectValue([
				{name: "path", value: StringValue(file.path)},
				{name: "role", value: StringValue(file.role)},
				{name: "sha256", value: StringValue(ProjectJson.digest(bytes))},
				{name: "byteLength", value: NumberValue(Std.string(bytes.length))}
			]));
		}
		final effectiveInputs = ObjectValue([
			{name: "fingerprint", value: StringValue(name)},
			{name: "files", value: ArrayValue(records)}
		]);
		final lock = ObjectValue([
			{
				name: "components",
				value: ArrayValue([
					ObjectValue([
						{name: "id", value: StringValue("compiler.haxe")},
						{name: "version", value: StringValue(lockHaxe)}
					])
				])
			}
		]);
		final bootstrap = new ProjectBootstrap(root, ObjectValue([]), Buffer.from("{}", "utf8"), [], ["src"], ["test"], ["web"], ".wphx", "dist",
			"wordpress-hx.lock.json", "package.json", "package-lock.json");
		return CommentBlindInputs.identity(new ProjectContext(bootstrap, lock, Buffer.from("{}", "utf8"), effectiveInputs), sdk);
	}

	/** An SDK checkout in `<folder>/<name>-sdk` whose packages/hxx and packages/gutenberg pin the Haxe versions `markup` and `editor`. */
	static function sdk(folder:String, name:String, markup:String, editor:String):String {
		final root = Path.join(folder, name + "-sdk");
		writeHaxerc(Path.join(root, "packages/hxx"), markup);
		writeHaxerc(Path.join(root, "packages/gutenberg"), editor);
		return root;
	}

	/** A `.haxerc` in `directory` that names Haxe `version`, as Lix writes it. */
	static function writeHaxerc(directory:String, version:String):Void {
		makeDirectory(directory);
		Fs.writeFileSync(Path.join(directory, ".haxerc"), '{\n  "version": "' + version + '",\n  "resolveLibs": "scoped"\n}\n');
	}

	static function makeDirectory(path:String):Void {
		if (Fs.existsSync(path)) {
			return;
		}
		makeDirectory(Path.dirname(path));
		Fs.mkdirSync(path);
	}

	static function check(name:String, passed:Bool):Void {
		if (!passed) {
			failures++;
			Sys.println("FAIL " + name);
		}
	}
}

private typedef ProjectFile = {
	final path:String;
	final role:String;
	final text:String;
}
