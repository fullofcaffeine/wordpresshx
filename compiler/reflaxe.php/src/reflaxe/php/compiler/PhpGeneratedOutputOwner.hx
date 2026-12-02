package reflaxe.php.compiler;

import haxe.crypto.Sha256;
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import reflaxe.php.ir.PhpSha256;

private typedef PhpOwnedFileRecord = {
	final path:String;
	final sha256:String;
	final byteLength:Int;
}

/** One fully rendered file admitted to the compiler-owned publication transaction. **/
class PhpOwnedGeneratedFile {
	public final path:String;
	public final content:String;
	public final sha256:String;
	public final byteLength:Int;

	public function new(path:String, content:String) {
		this.path = PhpGeneratedOutputOwner.validateRelativePath(path);
		if (content == null) {
			throw "reflaxe.php generated content cannot be null";
		}
		this.content = content;
		final bytes = Bytes.ofString(content);
		this.sha256 = PhpSha256.ofString(content);
		this.byteLength = bytes.length;
	}
}

/**
	Exact hash ownership of the generated files in one output root.

	The root may also hold files reflaxe.php does not own; they are never
	touched. Publication never leaves a torn file or a state that blocks the
	next build:

	1. Every changed file is written and verified under STAGE_DIRECTORY. A build
	   stopped here leaves the previous output as it was.
	2. The new manifest is written to NEXT_MANIFEST_PATH (through a temporary
	   file and a rename). From here on, each owned file holds either the bytes
	   the manifest records or the bytes this journal records.
	3. Each staged file is renamed over its target (a rename replaces the whole
	   file), stale owned files are deleted, and the journal is renamed over the
	   manifest.

	A journal left by a stopped build is a second ownership claim: the next
	publish accepts a file that matches either the manifest or the journal and
	then publishes its own files in the ordinary way. Generated files the user
	edited are refused, and files the user deleted are regenerated.

	One build at a time publishes into a root: steps 1 to 3 and the checks
	before them run while the build holds LOCK_PATH (see PhpOutputLock). A
	second build waits for it, for at most `lockWaitSeconds`, and then fails
	before it writes anything. A rebuild whose files are already published only
	reads the root, so it does not take the lock.
**/
class PhpGeneratedOutputOwner {
	public static final MANIFEST_PATH = ".reflaxe.php-owned-files.v1";
	public static final NEXT_MANIFEST_PATH = ".reflaxe.php-owned-files.v1.next";
	public static final STAGE_DIRECTORY = ".reflaxe.php-stage";
	public static final LOCK_PATH = ".reflaxe.php-lock";
	static final RESERVED_PREFIX = ".reflaxe.php-";
	static final HEADER = "reflaxe.php-owned-files.v1";
	static final SHA256 = ~/^[0-9a-f]{64}$/;

	final outputRoot:String;
	final fault:Null<(checkpoint:String) -> Void>;
	final lockWaitSeconds:Float;

	public function new(outputRoot:String, ?fault:(checkpoint:String) -> Void, lockWaitSeconds:Float = 30.0) {
		if (outputRoot == null || StringTools.trim(outputRoot).length == 0) {
			throw "reflaxe.php output root cannot be empty";
		}
		this.outputRoot = Path.normalize(FileSystem.absolutePath(outputRoot));
		this.fault = fault;
		this.lockWaitSeconds = lockWaitSeconds;
	}

	public function publish(files:Array<PhpOwnedGeneratedFile>):Void {
		final planned = indexPlanned(files);
		if (isPublished(planned)) {
			return;
		}
		if (!FileSystem.exists(outputRoot)) {
			FileSystem.createDirectory(outputRoot);
		}
		final lock = PhpOutputLock.acquire(absolutePath(LOCK_PATH), lockWaitSeconds, checkpoint);
		try {
			publishLocked(files, planned);
		} catch (error:haxe.Exception) {
			try {
				lock.release();
			} catch (_:haxe.Exception) {
				// Report why the publication failed, not the cleanup. A lock left
				// here names a process that ends with this build or, in a compile
				// server, a token this process no longer holds: the next build
				// deletes it.
			}
			throw error;
		}
		lock.release();
	}

	function publishLocked(files:Array<PhpOwnedGeneratedFile>, planned:Map<String, PhpOwnedGeneratedFile>):Void {
		final manifest = readManifest(MANIFEST_PATH);
		final journal = readManifest(NEXT_MANIFEST_PATH);
		final claims = ownershipClaims(manifest, journal);
		final currentDigests = preflight(planned, claims);
		if (journal.length == 0 && matchesPublishedOutput(planned, manifest)) {
			// Another build published these files while this one waited for the
			// lock: preflight proved every existing file has the planned bytes.
			return;
		}
		deleteFileIfPresent(absolutePath(NEXT_MANIFEST_PATH) + ".tmp");
		deleteTree(absolutePath(STAGE_DIRECTORY));

		final ordered = files.copy();
		ordered.sort((left, right) -> compareText(left.path, right.path));
		final staged:Array<PhpOwnedGeneratedFile> = [];
		for (file in ordered) {
			// A file that already holds the planned bytes is not staged, so its
			// bytes and modification time stay as they are.
			if (currentDigests.get(file.path) == file.sha256) {
				continue;
			}
			final stagePath = stagedPath(file.path);
			ensureParent(stagePath);
			File.saveContent(stagePath, file.content);
			if (digestFile(stagePath) != file.sha256) {
				throw "reflaxe.php staged bytes failed verification for " + file.path;
			}
			staged.push(file);
		}
		checkpoint("after-staging");

		final journalPath = absolutePath(NEXT_MANIFEST_PATH);
		File.saveContent(journalPath + ".tmp", manifestContent(ordered));
		FileSystem.rename(journalPath + ".tmp", journalPath);
		checkpoint("after-journal");

		for (file in staged) {
			final stagePath = stagedPath(file.path);
			if (!FileSystem.exists(stagePath)) {
				throw "reflaxe.php staging changed during publish (is another build writing to " + outputRoot + "?): " + file.path;
			}
			final target = absolutePath(file.path);
			ensureParent(target);
			FileSystem.rename(stagePath, target);
			checkpoint("after-switch:" + file.path);
		}
		for (path => _ in claims) {
			// Only files that preflight saw and verified are deleted. A path that
			// differs from a planned path only by letter case may name the file
			// that was just published on a case-insensitive file system.
			if (!planned.exists(path) && currentDigests.exists(path)) {
				deleteFileIfPresent(absolutePath(path));
			}
		}
		FileSystem.rename(journalPath, absolutePath(MANIFEST_PATH));
		deleteTree(absolutePath(STAGE_DIRECTORY));
		checkpoint("after-manifest");
	}

	function checkpoint(name:String):Void {
		if (fault != null) {
			fault(name);
		}
	}

	static public function validateRelativePath(value:String):String {
		if (value == null || value.length == 0 || value.indexOf("\x00") >= 0 || value.indexOf("\t") >= 0 || value.indexOf("\n") >= 0) {
			throw "reflaxe.php generated path is invalid";
		}
		final normalized = value.split("\\").join("/");
		if (StringTools.startsWith(normalized, "/") || normalized.indexOf(":") >= 0) {
			throw "reflaxe.php generated path must be relative: " + value;
		}
		for (segment in normalized.split("/")) {
			if (segment.length == 0 || segment == "." || segment == "..") {
				throw "reflaxe.php generated path contains an unsafe segment: " + value;
			}
		}
		if (StringTools.startsWith(normalized, RESERVED_PREFIX)) {
			throw "reflaxe.php generated path uses a reserved owner path: " + value;
		}
		return normalized;
	}

	function indexPlanned(files:Array<PhpOwnedGeneratedFile>):Map<String, PhpOwnedGeneratedFile> {
		final result = new Map<String, PhpOwnedGeneratedFile>();
		// macOS and Windows file systems ignore letter case by default, so two
		// such paths would be one file there.
		final byFoldedPath = new Map<String, String>();
		for (file in files) {
			if (result.exists(file.path)) {
				throw "Duplicate reflaxe.php generated path: " + file.path;
			}
			final folded = file.path.toLowerCase();
			final previous = byFoldedPath.get(folded);
			if (previous != null) {
				throw "reflaxe.php generated paths differ only by letter case: " + previous + " and " + file.path;
			}
			byFoldedPath.set(folded, file.path);
			result.set(file.path, file);
		}
		return result;
	}

	function readManifest(relative:String):Array<PhpOwnedFileRecord> {
		final path = absolutePath(relative);
		if (!FileSystem.exists(path)) {
			return [];
		}
		if (FileSystem.isDirectory(path)) {
			throw "reflaxe.php ownership manifest path is a directory: " + relative;
		}
		return parseManifest(File.getContent(path), relative);
	}

	static function parseManifest(content:String, label:String):Array<PhpOwnedFileRecord> {
		final lines = content.split("\n");
		if (lines.length < 2 || lines[0] != HEADER || lines[lines.length - 1] != "") {
			throw "reflaxe.php ownership manifest is malformed: " + label;
		}
		final result:Array<PhpOwnedFileRecord> = [];
		final seen = new Map<String, Bool>();
		for (lineIndex in 1...lines.length - 1) {
			final fields = lines[lineIndex].split("\t");
			if (fields.length != 3 || !SHA256.match(fields[0])) {
				throw "reflaxe.php ownership manifest record is malformed: " + label;
			}
			final byteLength = Std.parseInt(fields[1]);
			final path = validateRelativePath(fields[2]);
			if (byteLength == null || byteLength < 0 || seen.exists(path)) {
				throw "reflaxe.php ownership manifest record is invalid: " + label;
			}
			seen.set(path, true);
			result.push({path: path, sha256: fields[0], byteLength: byteLength});
		}
		final sorted = result.copy();
		sorted.sort(compareRecords);
		for (index in 0...result.length) {
			if (result[index].path != sorted[index].path) {
				throw "reflaxe.php ownership manifest records are not canonical: " + label;
			}
		}
		return result;
	}

	/** Each owned path with the digests its file may hold: the manifest's and, after a stopped build, the journal's. **/
	static function ownershipClaims(manifest:Array<PhpOwnedFileRecord>, journal:Array<PhpOwnedFileRecord>):Map<String, Array<String>> {
		final claims = new Map<String, Array<String>>();
		for (record in manifest.concat(journal)) {
			final digests = claims.get(record.path);
			if (digests == null) {
				claims.set(record.path, [record.sha256]);
			} else if (!digests.contains(record.sha256)) {
				digests.push(record.sha256);
			}
		}
		return claims;
	}

	/**
		Check every existing file the publish would replace or delete, and return
		the digest of each owned file that exists. Nothing on disk changes when
		this fails.
	**/
	function preflight(planned:Map<String, PhpOwnedGeneratedFile>, claims:Map<String, Array<String>>):Map<String, String> {
		final currentDigests = new Map<String, String>();
		for (file in planned) {
			requireDirectoryParents(file.path);
			final target = absolutePath(file.path);
			if (!FileSystem.exists(target)) {
				continue;
			}
			if (FileSystem.isDirectory(target)) {
				throw "reflaxe.php generated destination is a directory: " + file.path;
			}
			final digests = claims.get(file.path);
			if (digests == null) {
				throw "reflaxe.php refuses to overwrite an unowned file: " + file.path;
			}
			final digest = digestFile(target);
			if (!digests.contains(digest)) {
				throw "reflaxe.php owned file was modified: " + file.path;
			}
			currentDigests.set(file.path, digest);
		}
		for (path => digests in claims) {
			if (planned.exists(path)) {
				continue;
			}
			final stale = absolutePath(path);
			if (!FileSystem.exists(stale)) {
				continue;
			}
			if (FileSystem.isDirectory(stale)) {
				throw "reflaxe.php stale owned file was modified: " + path;
			}
			final digest = digestFile(stale);
			if (!digests.contains(digest)) {
				throw "reflaxe.php stale owned file was modified: " + path;
			}
			currentDigests.set(path, digest);
		}
		return currentDigests;
	}

	/** Every existing folder on the way to a generated file must be a folder, or the rename into place would fail after the commit point. **/
	function requireDirectoryParents(relative:String):Void {
		final segments = relative.split("/");
		var current = outputRoot;
		for (index in 0...segments.length - 1) {
			current = Path.join([current, segments[index]]);
			if (!FileSystem.exists(current)) {
				return;
			}
			if (!FileSystem.isDirectory(current)) {
				throw "reflaxe.php generated path "
					+ relative
					+ " needs a folder where a file exists: "
					+ segments.slice(0, index + 1).join("/");
			}
		}
	}

	/**
		True when the root already holds exactly the planned files, each with the
		bytes the manifest records, and no publication is unfinished. It only
		reads, so an unchanged rebuild leaves the root and its timestamps alone
		and does not take the lock. Another build may change the root while this
		reads it, so a failed read only means "not known to be published": the
		locked publication reads everything again and reports real problems.
	**/
	function isPublished(planned:Map<String, PhpOwnedGeneratedFile>):Bool {
		try {
			if (FileSystem.exists(absolutePath(NEXT_MANIFEST_PATH))) {
				return false;
			}
			final manifest = readManifest(MANIFEST_PATH);
			if (!matchesPublishedOutput(planned, manifest)) {
				return false;
			}
			for (record in manifest) {
				final target = absolutePath(record.path);
				if (FileSystem.isDirectory(target) || digestFile(target) != record.sha256) {
					return false;
				}
			}
			return true;
		} catch (_:haxe.Exception) {
			return false;
		}
	}

	/** True when the planned files are exactly the files the manifest records, and all of them exist. **/
	function matchesPublishedOutput(planned:Map<String, PhpOwnedGeneratedFile>, manifest:Array<PhpOwnedFileRecord>):Bool {
		var plannedCount = 0;
		for (_ in planned) {
			plannedCount++;
		}
		if (manifest.length == 0 || manifest.length != plannedCount) {
			return false;
		}
		for (record in manifest) {
			final file = planned.get(record.path);
			if (file == null || file.sha256 != record.sha256 || file.byteLength != record.byteLength) {
				return false;
			}
			if (!FileSystem.exists(absolutePath(record.path))) {
				return false;
			}
		}
		return true;
	}

	static function manifestContent(ordered:Array<PhpOwnedGeneratedFile>):String {
		final lines = [HEADER];
		for (file in ordered) {
			lines.push(file.sha256 + "\t" + file.byteLength + "\t" + file.path);
		}
		return lines.join("\n") + "\n";
	}

	function stagedPath(relative:String):String {
		return Path.join([outputRoot, STAGE_DIRECTORY, relative]);
	}

	static function deleteFileIfPresent(path:String):Void {
		if (FileSystem.exists(path) && !FileSystem.isDirectory(path)) {
			FileSystem.deleteFile(path);
		}
	}

	static function deleteTree(path:String):Void {
		if (!FileSystem.exists(path)) {
			return;
		}
		if (!FileSystem.isDirectory(path)) {
			FileSystem.deleteFile(path);
			return;
		}
		for (entry in FileSystem.readDirectory(path)) {
			deleteTree(Path.join([path, entry]));
		}
		FileSystem.deleteDirectory(path);
	}

	function absolutePath(relative:String):String {
		return Path.join([outputRoot, relative]);
	}

	static function ensureParent(path:String):Void {
		final parent = Path.directory(path);
		if (!FileSystem.exists(parent)) {
			FileSystem.createDirectory(parent);
		}
	}

	static function digestFile(path:String):String {
		return Sha256.make(File.getBytes(path)).toHex().toLowerCase();
	}

	static function compareRecords(left:PhpOwnedFileRecord, right:PhpOwnedFileRecord):Int {
		return compareText(left.path, right.path);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
