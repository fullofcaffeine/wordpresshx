package wordpress.hx.gutenberg.block._internal;

import genes.ts.Unknown;
import genes.ts.UnknownNarrow;
import wordpress.hx.gutenberg.block.CommentAttributes;

/**
	The reads that `comment.name` of a `CommentAttributes` compiles to, one
	for each type of attribute that a block comment can hold
	(`CommentAttributeReads` chooses it).

	Each reads the comment's own property `name` and returns it when it has
	the attribute's type, and `fallback`, the attribute's default, otherwise:
	when the comment does not hold it, holds `null`, or holds a value of
	another type. That is what WordPress's parser does for an attribute of
	the block comment (`getBlockAttribute` in `@wordpress/blocks` 15.13.0),
	except that an `Int` must be a whole number within 32 bits, an enum value
	one of the enum's `@:wpValue` strings, and every item of an array of the
	item type. An array is a new copy. A read never throws: the checks are
	the `genes.ts.UnknownNarrow` guards, and a comment that is not an object
	holds no attribute.

	These functions change nothing and depend only on their arguments, so
	the effect check (`SaveEffects`, `WPX6123`) admits them in `isEligible`
	without reading their code.
**/
class CommentValues {
	public static function string<Old>(comment:CommentAttributes<Old>, name:String, fallback:String):String {
		final value = UnknownNarrow.string(field(comment, name));
		return value == null ? fallback : value;
	}

	public static function int<Old>(comment:CommentAttributes<Old>, name:String, fallback:Int):Int {
		final value = UnknownNarrow.int32(field(comment, name));
		return value == null ? fallback : value;
	}

	public static function float<Old>(comment:CommentAttributes<Old>, name:String, fallback:Float):Float {
		final value = UnknownNarrow.finiteNumber(field(comment, name));
		return value == null ? fallback : value;
	}

	public static function bool<Old>(comment:CommentAttributes<Old>, name:String, fallback:Bool):Bool {
		final value = UnknownNarrow.bool(field(comment, name));
		return value == null ? fallback : value;
	}

	/** An enum attribute: the constructor in `values` whose `@:wpValue` string is at the same index of `wires`. */
	public static function choice<Old, E>(comment:CommentAttributes<Old>, name:String, wires:Array<String>, values:Array<E>, fallback:E):E {
		final value = choose(field(comment, name), wires, values);
		return value == null ? fallback : value;
	}

	/** An array of enum values, each item read as `choice` reads one. */
	public static function choices<Old, E>(comment:CommentAttributes<Old>, name:String, wires:Array<String>, values:Array<E>, fallback:Array<E>):Array<E> {
		return items(field(comment, name), item -> choose(item, wires, values), fallback);
	}

	public static function strings<Old>(comment:CommentAttributes<Old>, name:String, fallback:Array<String>):Array<String> {
		return items(field(comment, name), UnknownNarrow.string, fallback);
	}

	public static function ints<Old>(comment:CommentAttributes<Old>, name:String, fallback:Array<Int>):Array<Int> {
		return items(field(comment, name), UnknownNarrow.int32, fallback);
	}

	public static function floats<Old>(comment:CommentAttributes<Old>, name:String, fallback:Array<Float>):Array<Float> {
		return items(field(comment, name), UnknownNarrow.finiteNumber, fallback);
	}

	public static function bools<Old>(comment:CommentAttributes<Old>, name:String, fallback:Array<Bool>):Array<Bool> {
		return items(field(comment, name), UnknownNarrow.bool, fallback);
	}

	/**
		The comment's own property `name`; nothing when the comment is not an
		object. Inline, as `items` is, so that `unknown`, the TypeScript type of
		a value that no guard has checked yet, stays inside the bodies of the
		reads, whose signatures name concrete types.
	**/
	static inline function field<Old>(comment:CommentAttributes<Old>, name:String):Unknown {
		final record = UnknownNarrow.record(comment._value());
		return record == null ? Unknown.fromBoundary(null) : record.get(name);
	}

	/** The constructor in `values` for the string `value`; nothing when it is not a string of `wires`. */
	static inline function choose<E>(value:Unknown, wires:Array<String>, values:Array<E>):Null<E> {
		final wire = UnknownNarrow.string(value);
		final index = wire == null ? -1 : wires.indexOf(wire);
		return index < 0 ? null : values[index];
	}

	/** Every item of the array `value`, checked by `item`; `fallback` when it is not an array or an item is of another type. */
	static inline function items<T>(value:Unknown, item:Unknown->Null<T>, fallback:Array<T>):Array<T> {
		final array = UnknownNarrow.array(value);
		final result:Array<T> = [];
		var all = array != null;
		if (array != null) {
			for (index in 0...array.length) {
				final checked = item(array.get(index));
				if (checked == null) {
					all = false;
				} else {
					result.push(checked);
				}
			}
		}
		return all ? result : fallback;
	}
}
