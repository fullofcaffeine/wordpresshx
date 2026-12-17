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
	in its own folder and gives the effective inputs and the project lock
	that `wphx dev` would read.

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

		// A Haxe source that the scan reads: a comment-only change keeps the identity.
		final before = identity(folder, "plain", audited, [source("src/app/Main.hx", "class Main {} // first note\n")]);
		final after = identity(folder, "plain-comment", audited, [source("src/app/Main.hx", "class Main {} // second, longer note\n")]);
		check("a project locked to the audited Haxe has an identity", before != null);
		check("a comment-only change keeps the identity", before != null && before == after);

		// The scan mirrors one Haxe lexer: a project locked to another Haxe is always built.
		check("a project locked to Haxe " + OTHER_HAXE + " has no identity",
			identity(folder, "other-haxe", OTHER_HAXE, [source("src/app/Main.hx", "class Main {} // first note\n")]) == null);

		// An asset .hx file that names a macro: Haxe could load it through the project root.
		final macroText = "class Generated {\n\tpublic static macro function make() return macro 1;\n}\n";
		check("an asset .hx file that names a macro gives no identity",
			identity(folder, "asset-macro", audited, [asset("web/Generated.hx", macroText)]) == null);

		// A .hxx file is only checked for markup imports, so the same text there is no macro.
		final twinText = "class Twin {\n\tpublic static macro function make() return macro 2;\n}\n";
		check("a .hxx file that names a macro has an identity", identity(folder, "markup-alone", audited, [source("src/app/Twin.hxx", twinText)]) != null);
		// The .hxx file comes first (src before web), and its bytes are the asset's: the asset's macro still counts.
		check("an asset .hx file with the bytes of a .hxx file listed before it still gives no identity",
			identity(folder, "markup-twin", audited, [source("src/app/Twin.hxx", twinText), asset("web/Twin.hx", twinText)]) == null);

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

	/** The identity of a project in `<folder>/<name>` that holds `files`, listed in this order, and whose lock names Haxe `haxe`. */
	static function identity(folder:String, name:String, haxe:String, files:Array<ProjectFile>):Null<String> {
		final root = Path.join(folder, name);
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
						{name: "version", value: StringValue(haxe)}
					])
				])
			}
		]);
		final bootstrap = new ProjectBootstrap(root, ObjectValue([]), Buffer.from("{}", "utf8"), [], ["src"], ["test"], ["web"], ".wphx", "dist",
			"wordpress-hx.lock.json", "package.json", "package-lock.json");
		return CommentBlindInputs.identity(new ProjectContext(bootstrap, lock, Buffer.from("{}", "utf8"), effectiveInputs));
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
