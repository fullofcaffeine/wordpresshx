package wordpress.hx.gutenberg.block._internal;

import genes.ts.Undefinable;
import genes.ts.Unknown;
import genes.ts.UnknownArray;
import genes.ts.UnknownNarrow;

/** JavaScript's `WeakMap`, which forgets an entry when nothing else holds its key. */
@:native("WeakMap")
extern class ObjectMap<Key, Value> {
	function new();
	function get(key:Key):Undefinable<Value>;
	function set(key:Key, value:Value):Void;
}

/**
	The reads that `comment.name` of a `CommentAttributes` compiles to, one
	for each type of attribute that a block comment can hold
	(`CommentAttributeReads` chooses it). `StoredAttributes` reads the enum
	attributes of `edit`, `save`, `migrate` and a transform with the same
	`choice` and `choices`.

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
	public static function string(stored:Unknown, name:String, fallback:String):String {
		final value = UnknownNarrow.string(field(stored, name));
		return value == null ? fallback : value;
	}

	public static function int(stored:Unknown, name:String, fallback:Int):Int {
		final value = UnknownNarrow.int32(field(stored, name));
		return value == null ? fallback : value;
	}

	public static function float(stored:Unknown, name:String, fallback:Float):Float {
		final value = UnknownNarrow.finiteNumber(field(stored, name));
		return value == null ? fallback : value;
	}

	public static function bool(stored:Unknown, name:String, fallback:Bool):Bool {
		final value = UnknownNarrow.bool(field(stored, name));
		return value == null ? fallback : value;
	}

	/** An enum attribute: the constructor in `values` whose `@:wpValue` string is at the same index of `wires`. */
	public static function choice<E>(stored:Unknown, name:String, wires:Array<String>, values:Array<E>, fallback:E):E {
		final value = choose(field(stored, name), wires, values);
		return value == null ? fallback : value;
	}

	/** An array of enum values, each item read as `choice` reads one. */
	public static function choices<E>(stored:Unknown, name:String, wires:Array<String>, values:Array<E>, fallback:Array<E>):Array<E> {
		return items(field(stored, name), item -> choose(item, wires, values), fallback);
	}

	/**
		`read`, the read of the array attribute `name`, which gives the same
		array each time for the same stored array, and the same default.
	**/
	public static function rememberList<E>(name:String, read:Unknown->Array<E>):Unknown->Array<E> {
		final results = new ObjectMap<UnknownArray, Array<E>>();
		var missing:Null<Array<E>> = null;
		return stored -> {
			final array = UnknownNarrow.array(field(stored, name));
			final known = array == null ? missing : results.get(array).orNull();
			if (known != null) {
				return known;
			}
			final result = read(stored);
			if (array == null) {
				missing = result;
			} else {
				results.set(array, result);
			}
			return result;
		};
	}

	public static function strings(stored:Unknown, name:String, fallback:Array<String>):Array<String> {
		return items(field(stored, name), UnknownNarrow.string, fallback);
	}

	public static function ints(stored:Unknown, name:String, fallback:Array<Int>):Array<Int> {
		return items(field(stored, name), UnknownNarrow.int32, fallback);
	}

	public static function floats(stored:Unknown, name:String, fallback:Array<Float>):Array<Float> {
		return items(field(stored, name), UnknownNarrow.finiteNumber, fallback);
	}

	public static function bools(stored:Unknown, name:String, fallback:Array<Bool>):Array<Bool> {
		return items(field(stored, name), UnknownNarrow.bool, fallback);
	}

	/**
		The own property `name` of the attributes; nothing when they are not an
		object. Inline, as `items` is, so that `unknown`, the TypeScript type of
		a value that no guard has checked yet, stays inside the bodies of the
		reads, whose results have concrete types.
	**/
	static inline function field(stored:Unknown, name:String):Unknown {
		final record = UnknownNarrow.record(stored);
		return record == null ? Unknown.fromBoundary(null) : record.get(name);
	}

	/** The constructor in `values` for the string `value`; nothing when it is not a string of `wires`. */
	static inline function choose<E>(value:Unknown, wires:Array<String>, values:Array<E>):Null<E> {
		final wire = UnknownNarrow.string(value);
		final index = wire == null ? -1 : wires.indexOf(wire);
		return index < 0 ? null : values[index];
	}

	/**
		Check every item. Even on missing or invalid input the caller may change
		the result, so never return the caller's fallback array itself.
	**/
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
		return all ? result : fallback.copy();
	}
}
