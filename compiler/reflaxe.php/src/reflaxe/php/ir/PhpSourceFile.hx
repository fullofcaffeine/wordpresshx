package reflaxe.php.ir;

import haxe.io.Bytes;

/** Authenticated UTF-8 source bytes under a logical, reproducible path. **/
class PhpSourceFile {
	public final id:String;
	public final rootId:String;
	public final path:String;
	public final kind:PhpSourceKind;
	public final content:String;
	public final sha256:String;
	public final byteLength:Int;
	public final lineCount:Int;

	final contentBytes:Bytes;
	var contentLines:Null<PhpLineIndex> = null;

	public function new(id:String, rootId:String, path:String, kind:PhpSourceKind, content:String) {
		this.id = PhpStableId.validate(id, "source ID");
		this.rootId = PhpStableId.validate(rootId, "source root ID");
		this.path = validatePath(path);
		if (kind == null || content == null || content.length == 0) {
			throw "Exact PHP source requires a kind and non-empty UTF-8 content";
		}
		if (content.indexOf("\r") != -1) {
			throw "Exact PHP source must use normalized LF line endings: " + path;
		}
		this.kind = kind;
		this.content = content;
		this.contentBytes = Bytes.ofString(content);
		this.byteLength = contentBytes.length;
		this.sha256 = PhpSha256.ofString(content);
		this.lineCount = countLines(contentBytes);
	}

	public function positionAt(byteOffset:Int):PhpSourcePosition {
		return lines().position(byteOffset);
	}

	/** The line index of this file's content, built on first use. **/
	public function lines():PhpLineIndex {
		if (contentLines == null) {
			contentLines = new PhpLineIndex(contentBytes);
		}
		return contentLines;
	}

	public function exactRange(startByte:Int, endByte:Int):PhpSourceRange {
		return PhpSourceRange.exact(this, startByte, endByte);
	}

	/** Convert a Unicode-character offset into the UTF-8 byte coordinates used by emitted maps. **/
	public function byteOffsetForCharacterOffset(characterOffset:Int):Int {
		if (characterOffset < 0 || characterOffset > content.length) {
			throw "Source character offset is out of bounds: " + characterOffset;
		}
		return Bytes.ofString(content.substr(0, characterOffset)).length;
	}

	public static function positionIn(bytes:Bytes, byteOffset:Int):PhpSourcePosition {
		if (bytes == null) {
			throw "PHP source byte offset is out of bounds: " + byteOffset;
		}
		return new PhpLineIndex(bytes).position(byteOffset);
	}

	public static function countLines(bytes:Bytes):Int {
		if (bytes == null || bytes.length == 0) {
			return 0;
		}
		var lines = 0;
		for (index in 0...bytes.length) {
			if (bytes.get(index) == 0x0a) {
				lines++;
			}
		}
		return lines + (bytes.get(bytes.length - 1) == 0x0a ? 0 : 1);
	}

	static function validatePath(value:String):String {
		if (value == null || value.length == 0 || value.indexOf("\x00") != -1) {
			throw "Exact PHP source requires a relative path";
		}
		final normalized = value.split("\\").join("/");
		if (StringTools.startsWith(normalized, "/") || normalized.indexOf(":") != -1 || ~/^[A-Za-z]:\//.match(normalized)) {
			throw "Exact PHP source path must be relative: " + value;
		}
		for (part in normalized.split("/")) {
			if (part.length == 0 || part == "." || part == "..") {
				throw "Exact PHP source path contains an unsafe segment: " + value;
			}
		}
		return normalized;
	}
}
