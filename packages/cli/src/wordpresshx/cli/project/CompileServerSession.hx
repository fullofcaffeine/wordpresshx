package wordpresshx.cli.project;

import js.node.Buffer;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import js.node.fs.Stats;
import wordpresshx.cli.CliFailure;

/**
	A ready project compile server (`haxe --wait`) and the private directory
	whose fixed paths let it reuse its cache from one build to the next.

	Haxe 4.3.7 keeps one cache for each set of defines, and reuses the typed
	module of a file whose time has not changed. A direct compile of
	`wphx build` writes the compile-time API, and names the files its macros
	write, below a new temporary directory. Through a server, a new directory
	on the class path or in a define would start a new cache on every build,
	so a server compile takes these paths from this directory instead. It
	lives as long as the server, and a file in it is written again only when
	its bytes differ (`writeIfChanged`), so that its time stays the same.
**/
class CompileServerSession {
	static inline final TEMPORARY_PREFIX = "wordpresshx-compile-server-";

	public final port:Int;

	final root:String;

	function new(port:Int, root:String) {
		this.port = port;
		this.root = root;
	}

	public static function create(port:Int):CompileServerSession {
		return new CompileServerSession(port, Fs.mkdtempSync(Path.join(Os.tmpdir(), TEMPORARY_PREFIX)));
	}

	/** The private directory of one kind of compile, such as `typing`; created when missing. */
	public function directory(name:String):String {
		final path = Path.join(root, name);
		ensureDirectory(path);
		return path;
	}

	/** Remove the session's directory with everything below it. */
	public function remove():Void {
		if (!StringTools.startsWith(root, Path.join(Os.tmpdir(), TEMPORARY_PREFIX)) || statsOf(root) == null) {
			return;
		}
		removeTree(root);
	}

	/**
		Write `bytes` to `path` unless the file already holds exactly these
		bytes. Anything else at the path, such as a link, is removed first, and
		the new file is created exclusively, so no link is followed.
	**/
	public static function writeIfChanged(path:String, bytes:Buffer):Void {
		final stats = statsOf(path);
		if (stats != null) {
			if (stats.isFile() && Buffer.compareBuffers(Fs.readFileSync(path), bytes) == 0) {
				return;
			}
			removeTree(path);
		}
		ensureDirectory(Path.dirname(path));
		Fs.writeFileSync(path, bytes, {flag: "wx", mode: 0x1a4});
	}

	/** Remove a file, link or directory tree if there is one. */
	public static function removePath(path:String):Void {
		if (statsOf(path) != null) {
			removeTree(path);
		}
	}

	static function statsOf(path:String):Null<Stats> {
		return try Fs.lstatSync(path) catch (_:haxe.Exception) null;
	}

	/** Create a private directory and its parents when missing; refuse a link or a file in its place. */
	public static function ensureDirectory(path:String):Void {
		final stats = statsOf(path);
		if (stats != null) {
			if (stats.isSymbolicLink() || !stats.isDirectory()) {
				throw new CliFailure("WPHX3303", "private compiler directory changed to a special file", 70, "haxe-typing-and-plan");
			}
			return;
		}
		final parent = Path.dirname(path);
		if (parent != path) {
			ensureDirectory(parent);
		}
		Fs.mkdirSync(path, 0x1c0);
	}

	static function removeTree(path:String):Void {
		final stats = Fs.lstatSync(path);
		if (!stats.isDirectory()) {
			Fs.unlinkSync(path);
			return;
		}
		for (name in Fs.readdirSync(path)) {
			removeTree(Path.join(path, name));
		}
		Fs.rmdirSync(path);
	}
}
