package deflate;

import js.node.Buffer;
import js.node.Fs;
import js.node.Zlib;
import wordpresshx.cli.project.Deflate;
import wordpresshx.cli.project.DeterministicZip;
import wordpresshx.cli.project.DeterministicZipEntry;

/**
	`Deflate`, the encoder of the plugin and theme ZIP, against Node's own zlib:
	it must give back every input byte for byte, and its own output shows how
	small the result has to be. Writes the hard cases to a ZIP, for a second reader.

	Run from packages/cli:

		haxe -lib hxnodejs -cp src -cp test/deflate/src -main deflate.CheckDeflate -js <file> && node <file> <zip>
**/
class CheckDeflate {
	static var failures = 0;
	static var seed = 1;
	static final entries:Array<DeterministicZipEntry> = [];

	static function main():Void {
		stored("empty", Buffer.alloc(0));
		stored("one-byte", Buffer.from("x"));
		stored("random", random(200000, 256));
		// Two different symbols and no copy, so the block has no distance.
		stored("two-bytes", Buffer.from("ab"));
		deflated("zeros", Buffer.alloc(1 << 20));
		deflated("one-value-short", Buffer.alloc(40, 97));
		deflated("long-repeats", Buffer.from([
			for (index in 0...4000)
				"public static function item" + index % 7 + "(): void {\n"
		].join("")));
		deflated("utf8-text", Buffer.from([for (index in 0...500) "héllo ☃ café " + index].join("\n"), "utf8"));
		// More literals than one block takes, and more than 64 KiB.
		deflated("many-blocks", random(300000, 17));
		// Symbol counts that grow like Fibonacci numbers ask for codes of more than 15 bits.
		deflated("skewed", skewed());
		// Copies of each length up to and over the longest, 258, and of overlapping ranges.
		deflated("each-length", Buffer.concat([
			for (length in 1...600)
				Buffer.concat([Buffer.alloc(length, 97), Buffer.from("-" + length)])
		]));
		deflated("binary-then-text", Buffer.concat([random(70000, 256), Buffer.alloc(70000, 98), random(3000, 256)]));

		// 32768 is the longest distance that deflate can name.
		final repeated = random(2000, 200);
		final reachable = Buffer.concat([repeated, random(32768 - 2000, 200), repeated]);
		final tooFar = Buffer.concat([repeated, random(32769 - 2000, 200), repeated]);
		deflated("distance-32768", reachable);
		deflated("distance-32769", tooFar);
		check(sizeOf(reachable) + 1500 < sizeOf(tooFar), "a copy at distance 32768 is used, and none at 32769");

		for (index in 0...3000) {
			final bytes = random(next(700), 1 + next(index % 2 == 0 ? 6 : 256));
			roundTrip("random case " + index, bytes);
		}

		final archive = DeterministicZip.create(entries);
		check(archive.equals(DeterministicZip.create(entries)), "two archives of the same entries are equal");
		Fs.writeFileSync(js.Node.process.argv[2], archive);

		if (failures > 0) {
			Sys.println(failures + " deflate check(s) failed");
			Sys.exit(1);
		}
		Sys.println("Deflate output is read back by zlib, byte for byte");
	}

	static function deflated(name:String, bytes:Buffer):Void {
		entries.push({path: "hard/" + name, bytes: bytes});
		check(roundTrip(name, bytes), name + " is compressed");
		// Room for our block header, where zlib can use a fixed code, and for its longer search.
		final reference = Zlib.deflateRawSync(bytes, {level: 9}).length;
		check(sizeOf(bytes) <= reference * 1.25 + 16, name + " takes " + sizeOf(bytes) + " bytes, zlib's level 9 " + reference);
	}

	static function stored(name:String, bytes:Buffer):Void {
		entries.push({path: "hard/" + name, bytes: bytes});
		check(!roundTrip(name, bytes), name + " stays stored");
	}

	/** Whether `Deflate` made the bytes smaller. When it did, zlib must give them back. **/
	static function roundTrip(name:String, bytes:Buffer):Bool {
		final compressed = Deflate.compress(bytes);
		if (compressed == null) {
			return false;
		}
		check(compressed.length < bytes.length, name + " did not get smaller");
		check(Zlib.inflateRawSync(compressed).equals(bytes), name + " came back changed");
		return true;
	}

	static function sizeOf(bytes:Buffer):Int {
		final compressed = Deflate.compress(bytes);
		return compressed == null ? bytes.length : compressed.length;
	}

	static function skewed():Buffer {
		final parts:Array<Buffer> = [];
		var count = 1;
		var following = 1;
		for (value in 0...24) {
			parts.push(Buffer.alloc(count, value));
			final sum = count + following;
			count = following;
			following = sum;
		}
		final bytes = Buffer.concat(parts);
		for (index in 1...bytes.length) {
			final other = next(index + 1);
			final value = bytes[index];
			bytes[index] = bytes[other];
			bytes[other] = value;
		}
		return bytes;
	}

	static function random(length:Int, values:Int):Buffer {
		final bytes = Buffer.alloc(length);
		for (index in 0...length) {
			bytes[index] = next(values);
		}
		return bytes;
	}

	/** The next of a fixed sequence of numbers (Lehmer's generator), below `limit`. **/
	static function next(limit:Int):Int {
		seed = (seed * 48271) % 2147483647;
		return (seed >> 8) % limit;
	}

	static function check(passed:Bool, name:String):Void {
		if (!passed) {
			failures++;
			Sys.println("FAIL: " + name);
		}
	}
}
