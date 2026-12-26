package wordpresshx.cli.project.development;

import haxe.Exception;
import js.node.Crypto;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.project.CompileServerSession;
import wordpresshx.cli.project.ProjectFiles;
import wordpresshx.cli.project.ProjectJson;
import wordpresshx.cli.project.development.DeveloperToolMaps.CopiedFile;

/**
	The copies of the plugin folder that the development WordPress site runs.

	A publish replaces the files of `build/wordpress/<slug>/` one at a time
	(ArtifactOwner), so a request that WordPress served from that folder during
	a publish could load old and new files together: an old main file that
	requires a new helper, or a new `block.json` with an old render file. The
	site therefore never reads that folder. `deploy` copies it, after the
	ownership transaction has committed, into `<directory>/g-<digest>/`, a
	folder that is never changed afterwards, and then names that copy in
	`<directory>/current`, a one-line file that it replaces with one rename.

	The site's containers see `<directory>` read-only at `CONTAINER_ROOT`. In
	the container, `wp-content/plugins/<slug>` is a symbolic link that the
	reload mu-plugin (`WordPressReloadAdapter`) points at the copy that
	`current` names, before WordPress loads plugins. PHP resolves that link
	once per request (`__DIR__` and its path cache), so every file a request
	loads comes from one copy. The link is made in the container, not here:
	Docker Desktop's file sharing keeps serving a replaced symbolic link of the
	host until the folder is listed again, while it shows a replaced file at
	once.

	A replaced copy stays for a minute (`retentionMs`), so that a request still
	running on it can finish; the first deploy after that removes it. The
	digest in the name covers each file's path and bytes, and a folder holds a
	`g-` name only while it is complete: it gets the name after its last file
	is written and loses it, by a rename, before its removal starts. So a
	deploy can reuse a copy of the same name.
**/
class PluginGenerations {
	public static inline final CONTAINER_ROOT = "/opt/wordpresshx/plugin";
	public static inline final POINTER = "current";
	static inline final DIRECTORY_MODE = 493; // 0755
	static inline final FILE_MODE = 420; // 0644

	final directory:String;
	final retentionMs:Float;

	/** Each replaced copy, with the time it stopped being the live one. */
	final replaced = new Map<String, Float>();

	var live:Null<String> = null;

	/** An empty `directory`, without what an earlier session left there. */
	public function new(directory:String, retentionMs:Float = 60000) {
		this.directory = directory;
		this.retentionMs = retentionMs;
		CompileServerSession.removePath(directory);
		Fs.mkdirSync(directory, DIRECTORY_MODE);
		Fs.chmodSync(directory, DIRECTORY_MODE);
	}

	/**
		Make the plugin folder `pluginDirectory` (relative to `projectRoot`) the
		live copy, and return its name. A failure leaves the previous copy live.
		The copy also has the source maps of `sourceMapDirectory`, if there are
		any (DeveloperToolMaps).
	**/
	public function deploy(projectRoot:String, pluginDirectory:String, sourceMapDirectory:String):String {
		final prefix = pluginDirectory + "/";
		final published:Array<CopiedFile> = [];
		for (path in ProjectFiles.discover(projectRoot, pluginDirectory, null, "published development plugin")) {
			final bytes = ProjectFiles.read(projectRoot, path, "published development plugin file", "service-start");
			published.push({relative: path.substr(prefix.length), bytes: bytes});
		}
		final files = DeveloperToolMaps.add(projectRoot, sourceMapDirectory, published);
		final listing = new StringBuf();
		for (file in files) {
			listing.add(file.relative + "\x00" + ProjectJson.digest(file.bytes) + "\n");
		}
		final name = "g-" + wordpresshx.cli.Content.digest(listing.toString()).substr(0, 16);
		final target = Path.join(directory, name);
		if (!Fs.existsSync(target)) {
			// Copied below a name that `current` never holds, then renamed: a copy under its final name is complete.
			final temporary = Path.join(directory, ".copy-" + Crypto.randomBytes(8).toString("hex"));
			try {
				makeDirectory(temporary);
				for (file in files) {
					final absolute = Path.join(temporary, file.relative);
					makeParents(temporary, Path.dirname(absolute));
					Fs.writeFileSync(absolute, file.bytes, {flag: "wx", mode: FILE_MODE});
					Fs.chmodSync(absolute, FILE_MODE);
				}
				Fs.renameSync(temporary, target);
			} catch (failure:Exception) {
				CompileServerSession.removePath(temporary);
				throw failure;
			}
		}
		final pointer = Path.join(directory, "." + POINTER + "-" + Crypto.randomBytes(8).toString("hex"));
		try {
			Fs.writeFileSync(pointer, name + "\n", {encoding: "utf8", flag: "wx", mode: FILE_MODE});
			Fs.chmodSync(pointer, FILE_MODE);
			Fs.renameSync(pointer, Path.join(directory, POINTER));
		} catch (failure:Exception) {
			CompileServerSession.removePath(pointer);
			throw failure;
		}
		final now = Date.now().getTime();
		final previous = live;
		if (previous != null && previous != name) {
			replaced.set(previous, now);
		}
		replaced.remove(name);
		live = name;
		removeExpired(now);
		return name;
	}

	/**
		Remove the copies replaced at least `retentionMs` before `now`. The site
		already runs the new copy, so a removal that fails is left for the next
		deploy, or for the removal of the whole directory when the site stops.
	**/
	function removeExpired(now:Float):Void {
		final expired = [for (old => since in replaced) if (now - since >= retentionMs) old];
		for (old in expired) {
			try {
				Fs.renameSync(Path.join(directory, old), Path.join(directory, ".remove-" + Crypto.randomBytes(8).toString("hex")));
				replaced.remove(old);
			} catch (_:Exception) {}
		}
		// Also what a copy or a pointer that failed left when its own cleanup failed; no deploy runs meanwhile.
		final names:Array<String> = try Fs.readdirSync(directory) catch (_:Exception) [];
		for (entry in names) {
			if (StringTools.startsWith(entry, ".remove-")
				|| StringTools.startsWith(entry, ".copy-")
				|| StringTools.startsWith(entry, "." + POINTER + "-")) {
				try {
					CompileServerSession.removePath(Path.join(directory, entry));
				} catch (_:Exception) {}
			}
		}
	}

	static function makeParents(root:String, absolute:String):Void {
		if (absolute == root || Fs.existsSync(absolute)) {
			return;
		}
		makeParents(root, Path.dirname(absolute));
		makeDirectory(absolute);
	}

	static function makeDirectory(absolute:String):Void {
		Fs.mkdirSync(absolute, DIRECTORY_MODE);
		Fs.chmodSync(absolute, DIRECTORY_MODE);
	}

	/**
		What made a deploy fail: a `CliFailure`'s message, or the start of a
		Node error's message (`ENOSPC: no space left on device`), without the
		absolute path that follows it.
	**/
	public static function cause(failure:Exception):String {
		final message = failure.message;
		final comma = message.indexOf(", ");
		return comma > 0 ? message.substr(0, comma) : message;
	}

	/** A deploy that failed: the site keeps its live copy. */
	public static function failure(message:String):CliFailure {
		return new CliFailure("WPHX2335", "Could not publish the plugin to the development WordPress site: " + message, 7, "watching", null, [
			"The site still runs the previous plugin generation; wphx dev tries again after its next build. Free disk space or fix the permissions of .wphx/runtime, then save a change."
		]);
	}
}
