package wordpresshx.cli;

import haxe.io.Bytes;
import js.node.Buffer;
import js.node.Crypto;

/**
	Lowercase hexadecimal SHA-256, computed by Node's native hash.

	The CLI hashes every owned file, emitted file, plan and manifest, several
	times per build; `haxe.crypto.Sha256`, a pure JavaScript implementation,
	cost about 30 ms of each `wphx dev` save on a small plugin, plus garbage
	collection. The digests are the same bytes as before (see `ofText`).
	The ownership runtime (OwnershipJson) keeps `haxe.crypto.Sha256`: its
	imports are an audited boundary (scripts/ownership/check-isolation.py).
**/
class Sha256Digest {
	public static function ofBytes(bytes:Buffer):String {
		return Crypto.createHash("sha256").update(bytes).digest("hex");
	}

	/**
		The SHA-256 of `text` in UTF-8, as `haxe.io.Bytes.ofString` encodes it,
		which the CLI used before. For a well-formed string Node's UTF-8
		encoder writes the same bytes. A string with an unpaired surrogate
		differs: Node writes U+FFFD for it, while `Bytes.ofString` encodes the
		surrogate's own value, so such a string is encoded by `Bytes.ofString`
		and its digest stays what it was.
	**/
	public static function ofText(text:String):String {
		return ofBytes(wellFormed(text) ? Buffer.from(text, "utf8") : Buffer.hxFromBytes(Bytes.ofString(text)));
	}

	/** Whether every surrogate in `text` is part of a pair (high, then low). */
	public static function wellFormed(text:String):Bool {
		final length = text.length;
		var index = 0;
		while (index < length) {
			final unit = StringTools.fastCodeAt(text, index);
			if (unit >= 0xD800 && unit <= 0xDBFF) {
				if (index + 1 >= length) {
					return false;
				}
				final next = StringTools.fastCodeAt(text, index + 1);
				if (next < 0xDC00 || next > 0xDFFF) {
					return false;
				}
				index += 2;
			} else if (unit >= 0xDC00 && unit <= 0xDFFF) {
				return false;
			} else {
				index++;
			}
		}
		return true;
	}
}
