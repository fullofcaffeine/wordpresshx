package wordpresshx.cli.project;

import js.lib.Int32Array;
import js.node.Buffer;

/**
	A deflate (RFC 1951) encoder for `DeterministicZip`.

	Node's own zlib does not promise equal bytes: they can change with the zlib
	version and with a Node that is linked to the system's zlib. This encoder uses
	only integer arithmetic and fixed orders, so equal input gives equal output
	everywhere.

	It looks for earlier copies of the next bytes through hash chains, and takes
	a longer copy that starts one byte later, as zlib does. Each block has its
	own Huffman codes.

	The choices made here are part of `DeterministicZip.FORMAT`: change that name
	when the same input would give other bytes.
**/
class Deflate {
	static inline final WINDOW = 32768;
	static inline final MIN_MATCH = 3;
	static inline final MAX_MATCH = 258;
	// How many earlier copies to compare at each byte; it bounds the work on repetitive input.
	static inline final MAX_CHAIN = 128;
	static inline final BLOCK_TOKENS = 32768;
	static inline final END_OF_BLOCK = 256;
	static final LENGTH_BASES = [
		3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
	];
	static final LENGTH_BITS = [
		0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
	];
	static final DISTANCE_BASES = [
		1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577
	];
	static final DISTANCE_BITS = [
		0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13
	];
	static final CODE_LENGTH_ORDER = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

	final input:Buffer;
	final heads = new Int32Array(WINDOW).fill(-1);
	final previous = new Int32Array(WINDOW);
	final output:Buffer;
	var written = 0;
	var pendingBits = 0;
	var pendingCount = 0;

	/** The deflated bytes of `input`, or null when they are not fewer than `input` has. **/
	public static function compress(input:Buffer):Null<Buffer> {
		return new Deflate(input).run();
	}

	function new(input:Buffer) {
		this.input = input;
		output = Buffer.alloc(input.length);
	}

	function run():Null<Buffer> {
		// A token is a literal byte, or a copy as length << 16 | distance.
		var tokens:Array<Int> = [];
		var position = 0;
		var copy = 0;
		while (position < input.length && written < output.length) {
			remember(position);
			final length = copy >>> 16;
			final next = length == MAX_MATCH ? 0 : findCopy(position + 1);
			if (length >= MIN_MATCH && next >>> 16 <= length) {
				tokens.push(copy);
				for (index in position + 1...position + length) {
					remember(index);
				}
				position += length;
				copy = findCopy(position);
			} else {
				tokens.push(input[position]);
				position++;
				copy = next;
			}
			if (tokens.length == BLOCK_TOKENS && position < input.length) {
				writeBlock(tokens, false);
				tokens = [];
			}
		}
		writeBlock(tokens, true);
		if (pendingCount > 0) {
			writeBits(0, 8 - pendingCount);
		}
		return written < input.length ? output.slice(0, written) : null;
	}

	inline function hash(position:Int):Int {
		return (input[position] << 10 ^ input[position + 1] << 5 ^ input[position + 2]) & (WINDOW - 1);
	}

	function remember(position:Int):Void {
		if (position + MIN_MATCH <= input.length) {
			final slot = hash(position);
			previous[position & (WINDOW - 1)] = heads[slot];
			heads[slot] = position;
		}
	}

	/** The longest earlier copy of the bytes at `position`, the nearest of equals, or 0. **/
	function findCopy(position:Int):Int {
		final limit = input.length - position < MAX_MATCH ? input.length - position : MAX_MATCH;
		if (limit < MIN_MATCH) {
			return 0;
		}
		var best = MIN_MATCH - 1;
		var distance = 0;
		var candidate = heads[hash(position)];
		var remaining = MAX_CHAIN;
		while (candidate >= 0 && position - candidate <= WINDOW && remaining > 0 && best < limit) {
			if (input[candidate + best] == input[position + best]) {
				var length = 0;
				while (length < limit && input[candidate + length] == input[position + length]) {
					length++;
				}
				if (length > best) {
					best = length;
					distance = position - candidate;
				}
			}
			candidate = previous[candidate & (WINDOW - 1)];
			remaining--;
		}
		return distance == 0 ? 0 : best << 16 | distance;
	}

	function writeBlock(tokens:Array<Int>, last:Bool):Void {
		final literalCounts = [for (_ in 0...286) 0];
		final distanceCounts = [for (_ in 0...30) 0];
		for (token in tokens) {
			if (token < END_OF_BLOCK) {
				literalCounts[token]++;
			} else {
				literalCounts[END_OF_BLOCK + 1 + rangeOf(LENGTH_BASES, token >>> 16)]++;
				distanceCounts[rangeOf(DISTANCE_BASES, token & 0xffff)]++;
			}
		}
		literalCounts[END_OF_BLOCK]++;
		final literalLengths = codeLengths(literalCounts, 15);
		final distanceLengths = codeLengths(distanceCounts, 15);
		writeBits(last ? 1 : 0, 1);
		writeBits(2, 2);
		writeCodeLengths(literalLengths, distanceLengths);

		final literalCodes = codes(literalLengths);
		final distanceCodes = codes(distanceLengths);
		for (token in tokens) {
			if (token < END_OF_BLOCK) {
				writeBits(literalCodes[token], literalLengths[token]);
			} else {
				final length = token >>> 16;
				final lengthRange = rangeOf(LENGTH_BASES, length);
				final lengthSymbol = END_OF_BLOCK + 1 + lengthRange;
				writeBits(literalCodes[lengthSymbol], literalLengths[lengthSymbol]);
				writeBits(length - LENGTH_BASES[lengthRange], LENGTH_BITS[lengthRange]);
				final distance = token & 0xffff;
				final distanceRange = rangeOf(DISTANCE_BASES, distance);
				writeBits(distanceCodes[distanceRange], distanceLengths[distanceRange]);
				writeBits(distance - DISTANCE_BASES[distanceRange], DISTANCE_BITS[distanceRange]);
			}
		}
		writeBits(literalCodes[END_OF_BLOCK], literalLengths[END_OF_BLOCK]);
	}

	/** The block's two codes, as run-length coded code lengths that have a Huffman code of their own (RFC 1951, 3.2.7). **/
	function writeCodeLengths(literalLengths:Array<Int>, distanceLengths:Array<Int>):Void {
		final literals = usedLength(literalLengths, 257);
		final distances = usedLength(distanceLengths, 1);
		final lengths = literalLengths.slice(0, literals).concat(distanceLengths.slice(0, distances));
		final symbols:Array<{symbol:Int, extra:Int, bits:Int}> = [];
		var index = 0;
		while (index < lengths.length) {
			final length = lengths[index];
			var run = 1;
			while (index + run < lengths.length && lengths[index + run] == length) {
				run++;
			}
			index += run;
			if (length > 0) {
				symbols.push({symbol: length, extra: 0, bits: 0});
				run--;
			}
			while (run >= 3) {
				final most = length > 0 ? 6 : 138;
				final part = run < most ? run : most;
				if (length > 0) {
					symbols.push({symbol: 16, extra: part - 3, bits: 2});
				} else if (part <= 10) {
					symbols.push({symbol: 17, extra: part - 3, bits: 3});
				} else {
					symbols.push({symbol: 18, extra: part - 11, bits: 7});
				}
				run -= part;
			}
			for (_ in 0...run) {
				symbols.push({symbol: length, extra: 0, bits: 0});
			}
		}
		final counts = [for (_ in 0...19) 0];
		for (item in symbols) {
			counts[item.symbol]++;
		}
		final symbolLengths = codeLengths(counts, 7);
		final symbolCodes = codes(symbolLengths);
		final ordered = [for (symbol in CODE_LENGTH_ORDER) symbolLengths[symbol]];
		final orderedCount = usedLength(ordered, 4);
		writeBits(literals - 257, 5);
		writeBits(distances - 1, 5);
		writeBits(orderedCount - 4, 4);
		for (index in 0...orderedCount) {
			writeBits(ordered[index], 3);
		}
		for (item in symbols) {
			writeBits(symbolCodes[item.symbol], symbolLengths[item.symbol]);
			writeBits(item.extra, item.bits);
		}
	}

	/**
		Optimal Huffman code lengths of at most `limit` bits, found with the
		package-merge algorithm. At least two symbols get a code, because some
		decoders refuse an incomplete one.
	**/
	static function codeLengths(counts:Array<Int>, limit:Int):Array<Int> {
		final leaves:Array<Package> = [
			for (symbol => count in counts)
				if (count > 0) {weight: count, symbols: [symbol]}
		];
		for (symbol in 0...2) {
			if (leaves.length < 2 && counts[symbol] == 0) {
				leaves.push({weight: 1, symbols: [symbol]});
			}
		}
		leaves.sort((left, right) -> left.weight != right.weight ? left.weight - right.weight : left.symbols[0] - right.symbols[0]);
		var packages = leaves;
		for (_ in 1...limit) {
			final merged:Array<Package> = [];
			var leaf = 0;
			var pair = 0;
			while (leaf < leaves.length || pair + 1 < packages.length) {
				final weight = pair + 1 < packages.length ? packages[pair].weight + packages[pair + 1].weight : 0;
				if (leaf < leaves.length && (weight == 0 || leaves[leaf].weight <= weight)) {
					merged.push(leaves[leaf++]);
				} else {
					merged.push({weight: weight, symbols: packages[pair].symbols.concat(packages[pair + 1].symbols)});
					pair += 2;
				}
			}
			packages = merged;
		}
		final lengths = [for (_ in counts) 0];
		for (item in packages.slice(0, 2 * leaves.length - 2)) {
			for (symbol in item.symbols) {
				lengths[symbol]++;
			}
		}
		return lengths;
	}

	/** The canonical codes of these lengths, with their bits reversed, as deflate writes them. **/
	static function codes(lengths:Array<Int>):Array<Int> {
		final result = [for (_ in lengths) 0];
		var code = 0;
		for (bits in 1...16) {
			code <<= 1;
			for (symbol => length in lengths) {
				if (length == bits) {
					var reversed = 0;
					for (bit in 0...bits) {
						reversed = reversed << 1 | (code >> bit & 1);
					}
					result[symbol] = reversed;
					code++;
				}
			}
		}
		return result;
	}

	/** The index of the last base that is not above `value`. **/
	static function rangeOf(bases:Array<Int>, value:Int):Int {
		var index = bases.length - 1;
		while (bases[index] > value) {
			index--;
		}
		return index;
	}

	/** The length without the zeros at the end, but at least `least`. **/
	static function usedLength(lengths:Array<Int>, least:Int):Int {
		var length = lengths.length;
		while (length > least && lengths[length - 1] == 0) {
			length--;
		}
		return length;
	}

	/** Output that does not fit is dropped: `run` then returns null. **/
	function writeBits(value:Int, count:Int):Void {
		pendingBits |= value << pendingCount;
		pendingCount += count;
		while (pendingCount >= 8) {
			if (written < output.length) {
				output[written] = pendingBits & 0xff;
			}
			written++;
			pendingBits >>>= 8;
			pendingCount -= 8;
		}
	}
}

private typedef Package = {
	final weight:Int;
	final symbols:Array<Int>;
}
