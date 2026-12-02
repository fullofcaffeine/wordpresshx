package reflaxe.php.compiler;

import eval.integers.Int64;
import eval.luv.Buffer;
import eval.luv.File.FileSync;
import eval.luv.Network;
import eval.luv.Pid;
import eval.luv.Process;
import haxe.crypto.Sha256;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

/** The build that holds a lock, as its lock file records it. **/
private typedef PhpOutputLockHolder = {
	final pid:Int;
	final host:String;
	final token:String;
}

private enum PhpOutputLockFile {
	Missing;

	/** Empty or partly written: its build may be writing it right now, or stopped while doing so. **/
	Unreadable;

	Held(holder:PhpOutputLockHolder);
}

/**
	The right to publish into one output folder, held by one build at a time.

	The lock file is created with create-new-or-fail (`O_CREAT | O_EXCL`), so
	only one build can create it. It records the process id, the host and a
	random token of its build. The host is the host name and, on Linux, the
	process-id namespace: a container can share the host name of the machine it
	runs on but not its process ids. A second build waits until the lock file is
	gone, for at most the wait it was given, and then fails with a message that
	names the other build and the lock file.

	A killed build leaves its lock file behind. When that build ran on this host
	and its process no longer exists, the next build deletes the lock file and
	creates its own. Before it deletes, it creates a marker file named after the
	abandoned lock's token (again create-new-or-fail) and reads the lock file
	again. Only one build can create that marker, and only the dead build could
	otherwise delete its own lock file, so a lock that a live build has just
	created is never deleted. A lock with this process's id that this process
	does not hold now is abandoned too: an earlier publication in a long-lived
	compile server left it, or an earlier process had the same id. A lock file
	from another host, or one that cannot be read, is never deleted
	automatically: the build fails after the wait and names the file to delete.
	Machines that share an output folder therefore need distinct host names.
**/
class PhpOutputLock {
	static final HEADER = "reflaxe.php-lock.v1";
	static final TOKEN = ~/^[0-9a-f]{32}$/;
	static final POLL_SECONDS = 0.05;

	/** The token of each lock this process holds now, by lock path. **/
	static final held = new Map<String, String>();

	final path:String;
	final token:String;

	function new(path:String, token:String) {
		this.path = path;
		this.token = token;
	}

	/**
		Create the lock file at `path`. `checkpoint` runs with "lock-busy" before
		each pause while another build holds it, and with "lock-abandoned" just
		before an abandoned lock is read the second time.
	**/
	public static function acquire(path:String, waitSeconds:Float, checkpoint:(name:String) -> Void):PhpOutputLock {
		final self = currentHolder();
		final deadline = Sys.time() + waitSeconds;
		while (true) {
			if (createExclusive(path, holderContent(self))) {
				return claimed(path, self);
			}
			final state = readLockFile(path);
			final deleted = switch state {
				case Held(holder) if (holder.host == self.host && holder.pid == self.pid && held.get(path) == holder.token):
					// This process cannot finish its other publication while it waits here.
					throw refusal(path, "in this process (pid " + holder.pid + ")");
				case Held(holder) if (holder.host == self.host && (holder.pid == self.pid || !isRunning(holder.pid))):
					deleteAbandoned(path, holder, self, checkpoint);
				case _:
					// Held by a running build, unreadable, or released since the
					// create call.
					false;
			};
			if (deleted) {
				continue;
			}
			// Every other retry passes this check, so the loop always ends.
			if (Sys.time() >= deadline) {
				// A last try: the other build may have finished since the first.
				if (createExclusive(path, holderContent(self))) {
					return claimed(path, self);
				}
				throw refusal(path, switch state {
					case Held(holder): "(process " + holder.pid + " on " + holder.host + ") and did not finish within " + waitSeconds + " s";
					case _: "and its lock file does not name the build (it may have stopped while creating it)";
				});
			}
			checkpoint("lock-busy");
			Sys.sleep(POLL_SECONDS);
		}
	}

	static function claimed(path:String, self:PhpOutputLockHolder):PhpOutputLock {
		held.set(path, self.token);
		return new PhpOutputLock(path, self.token);
	}

	/** Delete the lock file if it is still this lock's. **/
	public function release():Void {
		held.remove(path);
		switch readLockFile(path) {
			case Held(holder) if (holder.token == token):
				FileSystem.deleteFile(path);
			case _:
		}
	}

	static function refusal(path:String, detail:String):String {
		return "reflaxe.php cannot publish: another build is publishing to "
			+ Path.directory(path)
			+ " "
			+ detail
			+ ". If no build is running, delete "
			+ path
			+ ".";
	}

	static function currentHolder():PhpOutputLockHolder {
		final pid = Pid.getPid();
		final name = switch Network.getHostName() {
			case Ok(name): name;
			case Error(_): "unknown-host";
		};
		final host = switch FileSync.readLink("/proc/self/ns/pid") {
			case Ok(namespace): name + "/" + namespace.toString();
			case Error(_): name;
		};
		final token = Sha256.encode(pid + "\t" + host + "\t" + Sys.time() + "\t" + Std.random(0x3fffffff)).substr(0, 32);
		return {pid: pid, host: host, token: token};
	}

	static function holderContent(holder:PhpOutputLockHolder):String {
		return HEADER + "\n" + holder.pid + "\t" + holder.host + "\t" + holder.token + "\n";
	}

	/** True when this call created the file. **/
	static function createExclusive(path:String, content:String):Bool {
		switch FileSync.open(path, [WRONLY, CREAT, EXCL]) {
			case Error(UV_EEXIST):
				return false;
			case Error(error):
				throw "reflaxe.php cannot create lock file " + path + ": " + error.toString();
			case Ok(file):
				final buffer = Buffer.fromString(content);
				final written = FileSync.write(file, Int64.ofInt(0), [buffer]);
				FileSync.close(file);
				switch written {
					case Ok(count) if (count.toInt() == buffer.size()):
						return true;
					case _:
						FileSystem.deleteFile(path);
						throw "reflaxe.php cannot write lock file " + path;
				}
		}
	}

	static function readLockFile(path:String):PhpOutputLockFile {
		final content = try {
			File.getContent(path);
		} catch (_:haxe.Exception) {
			// Another build can delete the file between any two calls.
			return FileSystem.exists(path) ? Unreadable : Missing;
		}
		final lines = content.split("\n");
		if (lines.length != 3 || lines[0] != HEADER || lines[2] != "") {
			return Unreadable;
		}
		final fields = lines[1].split("\t");
		final pid = fields.length == 3 ? Std.parseInt(fields[0]) : null;
		if (pid == null || pid <= 0 || fields[1].length == 0 || !TOKEN.match(fields[2])) {
			return Unreadable;
		}
		return Held({pid: pid, host: fields[1], token: fields[2]});
	}

	static function isRunning(pid:Int):Bool {
		// Signal 0 only checks that the process exists. A process of another
		// user (EPERM) still exists; an unexpected error is treated as running.
		return switch Process.killPid(pid, 0) {
			case Error(UV_ESRCH): false;
			case _: true;
		};
	}

	/** Delete the lock file of a build whose process is gone. False when another build is deleting it. **/
	static function deleteAbandoned(path:String, abandoned:PhpOutputLockHolder, self:PhpOutputLockHolder, checkpoint:(name:String) -> Void):Bool {
		final marker = path + ".abandoned-" + abandoned.token;
		if (!createExclusive(marker, holderContent(self))) {
			return false;
		}
		checkpoint("lock-abandoned");
		switch readLockFile(path) {
			case Held(holder) if (holder.token == abandoned.token):
				FileSystem.deleteFile(path);
			case _:
		}
		FileSystem.deleteFile(marker);
		return true;
	}
}
