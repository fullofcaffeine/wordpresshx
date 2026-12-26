package wordpresshx.cli.project;

import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.ownership.OwnershipJson;

/**
	A file of `externPhp`: PHP of another plugin, which declares functions and
	classes that the project's externs name. The check of the generated PHP
	reads a private copy of it; nothing runs or publishes it.
**/
class ExternPhpFile {
	/** The path from the project root, as the plugin declares it. */
	public final path:String;

	public final bytes:Buffer;
	public final sha256:String;

	function new(path:String, bytes:Buffer) {
		this.path = path;
		this.bytes = bytes;
		this.sha256 = OwnershipJson.digest(bytes);
	}

	/**
		The files of `paths`, which the plan reader has checked. A link is
		followed: the file is only read. The registry then says which bytes
		the current build has read, for `wphx dev`.
	**/
	public static function read(context:ProjectContext, paths:Array<String>):Array<ExternPhpFile> {
		final files = [
			for (path in paths) {
				final absolute = Path.join(context.bootstrap.root, path);
				if (!Fs.existsSync(absolute) || !Fs.statSync(absolute).isFile()) {
					throw new CliFailure("WPHX3508", "`externPhp` names " + path + ", which is not a file", 6, "haxe-typing-and-plan", path,
						["Correct the path in `WordPress.plugin`: it starts at the project root."]);
				}
				new ExternPhpFile(path, Fs.readFileSync(absolute));
			}
		];
		PluginCompilationRegistry.putExternPhp(context.bootstrap.root, [for (file in files) file.path => file.sha256]);
		return files;
	}

	/** The SHA-256 of the file `path` as it is now; "" when it cannot be read. */
	public static function digest(root:String, path:String):String {
		return try OwnershipJson.digest(Fs.readFileSync(Path.join(root, path))) catch (_:haxe.Exception) "";
	}
}
