package wordpresshx.cli.project;

import js.node.Buffer;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import js.node.fs.Stats;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;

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
	The cache then keeps the standard library, the compile-time API and the
	SDK libraries typed; the project's own modules are typed again on every
	request (`WordPress.retypeProjectSources`).
**/
class CompileServerSession {
	/** The start of the private directory's name; `PrivateTemporaryDirectory` adds the process ID. */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-compile-server-";

	public final port:Int;

	/** The executable that sends this server's requests: the Haxe binary that the Lix shim runs, or `haxe` from PATH (ManagedCompiler.resolveClient). */
	public final haxe:String;

	/**
		Whether the server runs behind the Lix shim, because `haxe` on PATH,
		which starts it, is the shim or a script that starts it. A request sent
		through the shim names its Haxe version with `--haxe-version`, which
		only the shim's server reads; a plain Haxe server refuses it.
	**/
	public final lixServer:Bool;

	/** The last bundle of each editor script that this session's editor compiles wrote. */
	public final bundles = new LastEditorBundles();

	final root:String;

	function new(port:Int, haxe:String, lixServer:Bool, root:String) {
		this.port = port;
		this.haxe = haxe;
		this.lixServer = lixServer;
		this.root = root;
	}

	public static function create(port:Int, haxe:String, lixServer:Bool):CompileServerSession {
		return new CompileServerSession(port, haxe, lixServer, PrivateTemporaryDirectory.create(TEMPORARY_PREFIX));
	}

	/**
		The first arguments of every compile sent to this server. The server
		keeps its macro interpreter between requests unless `no-macro-cache`
		is defined. Requests with different defines then replace each other's
		copy of a macro class that both load, and Haxe resets the static
		variables of the newest copy only, while a macro that was not replaced
		uses an old one: the blocks of an earlier build were still registered
		(`WPX6111`). A reset in our macros would reach only one copy too.
		Haxe keeps the typed modules in either case.
	**/
	public function connect():Array<String> {
		return ["--connect", Std.string(port), "-D", "no-macro-cache"];
	}

	/**
		Whether the session's directory is still the private one this process
		made: a real directory and, outside Windows, owned by this user and
		closed to others. A temporary-file cleaner can remove it during a long
		session, and another user could then make a directory at that path.
	**/
	public function intact():Bool {
		final stats = statsOf(root);
		if (stats == null || stats.isSymbolicLink() || !stats.isDirectory()) {
			return false;
		}
		final nodeProcess = NodeGlobals.process();
		return nodeProcess.platform == "win32" || (stats.uid == nodeProcess.getuid() && stats.mode & 0x3f == 0);
	}

	/** The private directory of one kind of compile, such as `typing`; created when missing. */
	public function directory(name:String):String {
		if (!intact()) {
			throw new CliFailure("WPHX3303", "the compile server's private directory was removed or changed; the next build starts a new one", 70,
				"haxe-typing-and-plan");
		}
		final path = Path.join(root, name);
		ensureDirectory(path);
		return path;
	}

	/** Remove the session's directory with everything below it; a directory that is no longer intact is not this process's to remove. */
	public function remove():Void {
		if (!StringTools.startsWith(root, Path.join(Os.tmpdir(), TEMPORARY_PREFIX)) || !intact()) {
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
