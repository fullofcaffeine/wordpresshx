package reflaxe.php.ir;

import haxe.io.Bytes;

/**
	Line and column lookup for one UTF-8 buffer.

	Built once in one pass over the bytes; each lookup is then a binary search
	over line starts. It replaces a rescan from byte 0 on every lookup, which
	made source-map construction quadratic in file size (2,310 rescans for the
	semantic-matrix fixture alone).
**/
class PhpLineIndex {
	public final length:Int;

	final bytes:Bytes;
	final lineStarts:Array<Int>;

	public function new(bytes:Bytes) {
		if (bytes == null) {
			throw "PHP line index requires bytes";
		}
		this.bytes = bytes;
		this.length = bytes.length;
		lineStarts = [0];
		for (index in 0...bytes.length) {
			if (bytes.get(index) == 0x0a) {
				lineStarts.push(index + 1);
			}
		}
	}

	/** One-based line and zero-based byte column of `byteOffset`. **/
	public function position(byteOffset:Int):PhpSourcePosition {
		if (byteOffset < 0 || byteOffset > length) {
			throw "PHP source byte offset is out of bounds: " + byteOffset;
		}
		if (byteOffset < length && (bytes.get(byteOffset) & 0xc0) == 0x80) {
			throw "PHP source byte offset splits a UTF-8 sequence: " + byteOffset;
		}
		// The line is the last one whose start is at or before byteOffset.
		var low = 0;
		var high = lineStarts.length - 1;
		while (low < high) {
			final middle = (low + high + 1) >> 1;
			if (lineStarts[middle] <= byteOffset) {
				low = middle;
			} else {
				high = middle - 1;
			}
		}
		return new PhpSourcePosition(low + 1, byteOffset - lineStarts[low]);
	}
}
