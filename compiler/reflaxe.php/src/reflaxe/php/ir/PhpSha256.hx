package reflaxe.php.ir;

import haxe.crypto.Sha256;
import haxe.io.Bytes;

/**
	Lower-case hex SHA-256 of UTF-8 text, computed once per distinct text.

	`haxe.crypto.Sha256` is plain Haxe, so in the macro interpreter it was the
	largest single build cost, and one build hashed the same rendered files
	more than once (for its range map and again as an owned output). Digests
	are cached by the exact text, so a cached answer is always the answer for
	those bytes. In macro code statics reset on every compile-server request,
	so the cache lives for one compilation. Hashing bytes read back from disk
	to verify a write deliberately does not use this cache.
**/
class PhpSha256 {
	static final digests = new Map<String, String>();

	public static function ofString(text:String):String {
		final cached = digests.get(text);
		if (cached != null) {
			return cached;
		}
		final digest = Sha256.make(Bytes.ofString(text)).toHex().toLowerCase();
		digests.set(text, digest);
		return digest;
	}
}
