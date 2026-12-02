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
	touched. A publish never leaves a partial tree that blocks the next build:

	1. Every changed file is written and verified under STAGE_DIRECTORY. A build
	   stopped here leaves the previous tree as it was.
	2. The new manifest is written to NEXT_MANIFEST_PATH (through a temporary
	   file and a rename). This is the commit point.
	3. Each staged file is renamed over its target, stale owned files are
	   deleted, and the journal is renamed over the manifest.

	A build stopped after step 2 leaves the journal behind, and the next publish
	finishes step 3 before it does anything else. Each rename replaces one whole
	file, so no target ever holds partly written bytes.
**/
class PhpGeneratedOutputOwner {
	public static final MANIFEST_PATH = ".reflaxe.php-owned-files.v1";
	public static final NEXT_MANIFEST_PATH = ".reflaxe.php-owned-files.v1.next";
	public static final STAGE_DIRECTORY = ".reflaxe.php-stage";
	static final RESERVED_PREFIX = ".reflaxe.php-";
	static final HEADER = "reflaxe.php-owned-files.v1";
	static final SHA256 = ~/^[0-9a-f]{64}$/;

	final outputRoot:String;
	final fault:Null<(checkpoint:String) -> Void>;

	public function new(outputRoot:String, ?fault:(checkpoint:String) -> Void) {
		if (outputRoot == null || StringTools.trim(outputRoot).length == 0) {
			throw "reflaxe.php output root cannot be empty";
		}
		this.outputRoot = Path.normalize(FileSystem.absolutePath(outputRoot));
		this.fault = fault;
	}

	public function publish(files:Array<PhpOwnedGeneratedFile>):Void {
		finishInterruptedPublish();
		final planned = indexPlanned(files);
		final previousManifest = readPreviousManifest();
		preflight(planned, previousManifest);
		if (matchesPublishedOutput(planned, previousManifest)) {
			// preflight proved every existing file still has the bytes the
			// previous manifest records, and those equal the planned files: the
			// output is already published. Leave it (and its timestamps) alone.
			return;
		}
		final previousDigests = new Map<String, String>();
		for (record in previousManifest) {
			previousDigests.set(record.path, record.sha256);
		}
		if (!FileSystem.exists(outputRoot)) {
			FileSystem.createDirectory(outputRoot);
		}
		for (file in files) {
			// An existing target was verified against its previous digest in
			// preflight; an unchanged file is not staged, so its bytes and
			// modification time stay as they are.
			if (FileSystem.exists(absolutePath(file.path)) && previousDigests.get(file.path) == file.sha256) {
				continue;
			}
			final stagePath = stagedPath(file.path);
			ensureParent(stagePath);
			File.saveContent(stagePath, file.content);
			if (digestFile(stagePath) != file.sha256) {
				throw "reflaxe.php staged bytes failed verification for " + file.path;
			}
		}
		checkpoint("after-staging");
		final journal = absolutePath(NEXT_MANIFEST_PATH);
		final journalTemporary = journal + ".tmp";
		File.saveContent(journalTemporary, manifestContent(files));
		FileSystem.rename(journalTemporary, journal);
		checkpoint("after-journal");
		finishPublish(parseManifest(File.getContent(journal)), previousManifest, true);
	}

	/** Finish a publish that stopped after its commit point, or discard one that stopped before it. **/
	function finishInterruptedPublish():Void {
		final journal = absolutePath(NEXT_MANIFEST_PATH);
		deleteFileIfPresent(journal + ".tmp");
		if (FileSystem.exists(journal)) {
			finishPublish(parseManifest(File.getContent(journal)), readPreviousManifest(), false);
		} else {
			deleteTree(absolutePath(STAGE_DIRECTORY));
		}
	}

	/**
		Switch the journal's files into place. `targetsVerified` is true when
		preflight has just proved every existing target holds its previously
		recorded bytes, so they need not be hashed again.
	**/
	function finishPublish(next:Array<PhpOwnedFileRecord>, previous:Array<PhpOwnedFileRecord>, targetsVerified:Bool):Void {
		final previousByPath = new Map<String, PhpOwnedFileRecord>();
		for (record in previous) {
			previousByPath.set(record.path, record);
		}
		final nextPaths = new Map<String, Bool>();
		for (record in next) {
			nextPaths.set(record.path, true);
			final target = absolutePath(record.path);
			final staged = stagedPath(record.path);
			if (FileSystem.exists(staged)) {
				if (digestFile(staged) != record.sha256) {
					throw "reflaxe.php staged file does not match the publish journal: " + record.path;
				}
				final previousRecord = previousByPath.get(record.path);
				if (!targetsVerified
					&& FileSystem.exists(target)
					&& !hasRecordedBytes(target, record)
					&& (previousRecord == null || !hasRecordedBytes(target, previousRecord))) {
					throw "reflaxe.php owned file was modified: " + record.path;
				}
				ensureParent(target);
				FileSystem.rename(staged, target);
				checkpoint("after-switch:" + record.path);
			} else if (!FileSystem.exists(target) || (!targetsVerified && !hasRecordedBytes(target, record))) {
				throw "reflaxe.php cannot finish an interrupted publish: " + record.path + " is neither staged nor published";
			}
		}
		for (record in previous) {
			if (!nextPaths.exists(record.path)) {
				final stale = absolutePath(record.path);
				if (FileSystem.exists(stale) && !FileSystem.isDirectory(stale) && (targetsVerified || hasRecordedBytes(stale, record))) {
					FileSystem.deleteFile(stale);
				}
			}
		}
		FileSystem.rename(absolutePath(NEXT_MANIFEST_PATH), absolutePath(MANIFEST_PATH));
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
		for (file in files) {
			if (result.exists(file.path)) {
				throw "Duplicate reflaxe.php generated path: " + file.path;
			}
			result.set(file.path, file);
		}
		return result;
	}

	function readPreviousManifest():Array<PhpOwnedFileRecord> {
		final manifest = absolutePath(MANIFEST_PATH);
		if (!FileSystem.exists(manifest)) {
			return [];
		}
		if (FileSystem.isDirectory(manifest)) {
			throw "reflaxe.php ownership manifest path is a directory";
		}
		return parseManifest(File.getContent(manifest));
	}

	static function parseManifest(content:String):Array<PhpOwnedFileRecord> {
		final lines = content.split("\n");
		if (lines.length < 2 || lines[0] != HEADER || lines[lines.length - 1] != "") {
			throw "reflaxe.php ownership manifest is malformed";
		}
		final result:Array<PhpOwnedFileRecord> = [];
		final seen = new Map<String, Bool>();
		for (lineIndex in 1...lines.length - 1) {
			final fields = lines[lineIndex].split("\t");
			if (fields.length != 3 || !SHA256.match(fields[0])) {
				throw "reflaxe.php ownership manifest record is malformed";
			}
			final byteLength = Std.parseInt(fields[1]);
			final path = validateRelativePath(fields[2]);
			if (byteLength == null || byteLength < 0 || seen.exists(path)) {
				throw "reflaxe.php ownership manifest record is invalid";
			}
			seen.set(path, true);
			result.push({path: path, sha256: fields[0], byteLength: byteLength});
		}
		final sorted = result.copy();
		sorted.sort(compareRecords);
		for (index in 0...result.length) {
			if (result[index].path != sorted[index].path) {
				throw "reflaxe.php ownership manifest records are not canonical";
			}
		}
		return result;
	}

	function preflight(planned:Map<String, PhpOwnedGeneratedFile>, previous:Array<PhpOwnedFileRecord>):Void {
		final previousByPath = new Map<String, PhpOwnedFileRecord>();
		for (record in previous) {
			previousByPath.set(record.path, record);
		}
		for (file in planned) {
			final target = absolutePath(file.path);
			if (!FileSystem.exists(target)) {
				continue;
			}
			if (FileSystem.isDirectory(target)) {
				throw "reflaxe.php generated destination is a directory: " + file.path;
			}
			final previousRecord = previousByPath.get(file.path);
			if (previousRecord == null) {
				throw "reflaxe.php refuses to overwrite an unowned file: " + file.path;
			}
			if (!hasRecordedBytes(target, previousRecord)) {
				throw "reflaxe.php owned file was modified: " + file.path;
			}
		}
		for (record in previous) {
			if (planned.exists(record.path)) {
				continue;
			}
			final stale = absolutePath(record.path);
			if (FileSystem.exists(stale) && (FileSystem.isDirectory(stale) || !hasRecordedBytes(stale, record))) {
				throw "reflaxe.php stale owned file was modified: " + record.path;
			}
		}
	}

	static function hasRecordedBytes(path:String, record:PhpOwnedFileRecord):Bool {
		final bytes = File.getBytes(path);
		return bytes.length == record.byteLength && Sha256.make(bytes).toHex().toLowerCase() == record.sha256;
	}

	/** True when the planned files are exactly the files the previous manifest records, and all of them exist. **/
	function matchesPublishedOutput(planned:Map<String, PhpOwnedGeneratedFile>, previous:Array<PhpOwnedFileRecord>):Bool {
		var plannedCount = 0;
		for (_ in planned) {
			plannedCount++;
		}
		if (previous.length == 0 || previous.length != plannedCount) {
			return false;
		}
		for (record in previous) {
			final file = planned.get(record.path);
			if (file == null || file.sha256 != record.sha256 || file.byteLength != record.byteLength) {
				return false;
			}
			final target = absolutePath(record.path);
			if (!FileSystem.exists(target) || FileSystem.isDirectory(target)) {
				return false;
			}
		}
		return true;
	}

	static function manifestContent(files:Array<PhpOwnedGeneratedFile>):String {
		final ordered = files.copy();
		ordered.sort((left, right) -> compareText(left.path, right.path));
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
