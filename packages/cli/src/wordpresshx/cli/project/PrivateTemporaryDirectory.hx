package wordpresshx.cli.project;

import js.node.Fs;
import js.node.Os;
import js.node.Path;
import js.node.fs.Stats;
import wordpresshx.cli.NodeGlobals;

/**
	A private directory that wphx makes in the system temporary directory,
	for one build step or for as long as `wphx dev` runs (a compile server's
	directory), and the removal of those that an earlier wphx left because it
	ended without its cleanup (SIGKILL, a crash).

	The name records the process that made it: `<prefix><process ID>-<six
	random characters>`. `removeStale` removes a directory with one of the
	given prefixes when it is a real directory (a link is never followed, also
	inside it), belongs to this user and is closed to others (outside Windows,
	where the temporary directory belongs to the user), and is stale: the
	process its name records has ended, or its name records no process (as
	wphx named them before) and it is older than a day, so that a running
	older wphx is unlikely to lose its directory (it would recover: a
	compile server whose directory is gone is replaced).
**/
class PrivateTemporaryDirectory {
	static inline final UNRECORDED_STALE_AFTER_MS = 86400000;
	static final RECORDED = ~/^([1-9][0-9]{0,9})-[A-Za-z0-9]{6}$/;
	static final UNRECORDED = ~/^[A-Za-z0-9]{6}$/;

	/**
		A new directory `<prefix><process ID>-XXXXXX`, mode 0700, in the system
		temporary directory, named through `parent` when given (the real path of
		the same directory).
	**/
	public static function create(prefix:String, ?parent:String):String {
		return Fs.mkdtempSync(Path.join(parent == null ? Os.tmpdir() : parent, prefix + Std.string(NodeGlobals.process().pid) + "-"));
	}

	/** Remove this user's stale directories with one of `prefixes` from the system temporary directory; a failure leaves the rest for the next start. */
	public static function removeStale(prefixes:Array<String>):Void {
		final parent = Os.tmpdir();
		final names = try Fs.readdirSync(parent) catch (_:haxe.Exception) [];
		final now = Date.now().getTime();
		for (name in names) {
			for (prefix in prefixes) {
				if (StringTools.startsWith(name, prefix) && stale(Path.join(parent, name), name.substr(prefix.length), now)) {
					try {
						CompileServerSession.removePath(Path.join(parent, name));
					} catch (_:haxe.Exception) {}
				}
			}
		}
	}

	static function stale(path:String, suffix:String, now:Float):Bool {
		final stats:Null<Stats> = try Fs.lstatSync(path) catch (_:haxe.Exception) null;
		if (stats == null || stats.isSymbolicLink() || !stats.isDirectory()) {
			return false;
		}
		final nodeProcess = NodeGlobals.process();
		if (nodeProcess.platform != "win32" && (stats.uid != nodeProcess.getuid() || stats.mode & 0x3f != 0)) {
			return false;
		}
		if (RECORDED.match(suffix)) {
			final owner = Std.parseInt(RECORDED.matched(1));
			return owner != null && owner != nodeProcess.pid && !ProcessLiveness.alive(owner);
		}
		return UNRECORDED.match(suffix) && now - stats.mtime.getTime() > UNRECORDED_STALE_AFTER_MS;
	}
}
