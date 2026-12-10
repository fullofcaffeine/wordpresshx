package digests;

import haxe.crypto.Sha256;
import haxe.io.Bytes;
import js.node.Buffer;
import wordpresshx.cli.Sha256Digest;

/**
	`Sha256Digest` (Node's native hash) against two independent references:
	the published SHA-256 test vectors (FIPS 180-2, written out by hand) and
	`haxe.crypto.Sha256` over `Bytes.ofString`, which the CLI used before, so
	every digest a build writes or compares stays the same.

	Run from packages/cli:

		haxe -lib hxnodejs -cp src -cp test/digests/src -main digests.CheckDigests -js <file> && node <file>
**/
class CheckDigests {
	static var failures = 0;

	static function main():Void {
		// FIPS 180-2, appendix B.1-B.3, and the empty message.
		vector("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
		vector("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
		vector("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
		vector(StringTools.lpad("", "a", 1000000), "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0");

		// Well-formed text: Node's UTF-8 encoder, compared with Bytes.ofString.
		for (text in [
			"",
			"plain ASCII text\n",
			"héllo ☃ café",
			"a surrogate pair: " + String.fromCharCode(0x1D11E) + " and " + String.fromCharCode(0x1F600),
			"{\"path\":\"src/a.hx\",\"sha256\":\"00\"}\n",
			StringTools.lpad("", "é", 70000)
		]) {
			sameAsHaxe(text, true);
		}

		// Text with an unpaired surrogate, which Node would encode as U+FFFD: the
		// digest must still be the one Bytes.ofString gives.
		final high = String.fromCharCode(0xD800);
		final low = String.fromCharCode(0xDC00);
		final last = String.fromCharCode(0xDBFF);
		for (text in [
			high,
			low,
			"a" + high + "b",
			"a" + low + "b",
			high + high + low,
			"x" + last,
			low + high,
			"é" + low
		]) {
			sameAsHaxe(text, false);
			if (Sha256Digest.ofBytes(Buffer.from(text, "utf8")) == haxeDigest(text)) {
				fail("Node's own UTF-8 encoding of " + describe(text) + " already matches Bytes.ofString, so the case proves nothing");
			}
		}

		// Bytes: every byte value, and a larger buffer that is not text.
		final everyByte = Buffer.alloc(256);
		for (index in 0...256) {
			everyByte[index] = index;
		}
		sameBytes(everyByte);
		final large = Buffer.alloc(1 << 20);
		for (index in 0...large.length) {
			large[index] = (index * 31 + 7) & 0xff;
		}
		sameBytes(large);
		sameBytes(Buffer.alloc(0));
		// A view into a larger buffer hashes only its own bytes.
		sameBytes(large.slice(1000, 1064));

		if (failures > 0) {
			Sys.println(failures + " digest check(s) failed");
			Sys.exit(1);
		}
		Sys.println("Sha256Digest matches the SHA-256 test vectors and haxe.crypto.Sha256");
	}

	static function vector(text:String, expected:String):Void {
		check(Sha256Digest.ofText(text) == expected, "test vector " + describe(text));
		check(Sha256Digest.ofBytes(Buffer.from(text, "utf8")) == expected, "test vector bytes " + describe(text));
	}

	static function sameAsHaxe(text:String, wellFormed:Bool):Void {
		check(Sha256Digest.wellFormed(text) == wellFormed, "well-formedness of " + describe(text));
		check(Sha256Digest.ofText(text) == haxeDigest(text), "text digest of " + describe(text));
	}

	static function sameBytes(bytes:Buffer):Void {
		check(Sha256Digest.ofBytes(bytes) == Sha256.make(bytes.hxToBytes()).toHex().toLowerCase(), "digest of " + bytes.length + " bytes");
	}

	static function haxeDigest(text:String):String {
		return Sha256.make(Bytes.ofString(text)).toHex().toLowerCase();
	}

	static function describe(text:String):String {
		if (text.length > 40) {
			return "a text of " + text.length + " code units";
		}
		final units:Array<String> = [];
		for (index in 0...text.length) {
			units.push(StringTools.hex(StringTools.fastCodeAt(text, index), 4));
		}
		return units.join(" ");
	}

	static function check(passed:Bool, name:String):Void {
		if (!passed) {
			fail(name);
		}
	}

	static function fail(message:String):Void {
		failures++;
		Sys.println("FAIL: " + message);
	}
}
