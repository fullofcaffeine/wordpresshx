package wordpresshx.api._internal;

import wordpresshx.api.PostUpdate;

/**
	One post meta value of an update: the key that the post type's class gives
	its field, and the value as text in the form that the generated sanitize
	callback takes and WordPress stores: an `Int`'s decimal text, and `"1"` or
	`"0"` for a `Bool`. A null text leaves the field as it is.
**/
typedef MetaValue = {
	final key:String;
	final text:Null<String>;
}

/**
	What `Posts.update` and `Posts.updateWithoutPermissionCheck` expand to.
	The write is private, as the reads of `TypedReads` are: it takes the names
	that the macro checked, so only the expanded calls reach it.
**/
@:noCompletion
final class TypedWrites {
	/** Write `values` to the post of `postType`, and read it again with `meta`; `checked` asks whether the user may. */
	static function update<T>(post:Null<{final id:Int;}>, postType:String, values:Array<MetaValue>, meta:Int->T, checked:Bool):PostUpdate<T> {
		if (post == null || post.id < 1) {
			return Refused;
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.update(post.id, postType, values, meta, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** A `String` field's value. */
	public static function text(key:String, value:Null<String>):MetaValue {
		return {key: key, text: value};
	}

	/** An `Int` field's value. */
	public static function number(key:String, value:Null<Int>):MetaValue {
		return {key: key, text: value == null ? null : Std.string(value)};
	}

	/** A `Bool` field's value. */
	public static function flag(key:String, value:Null<Bool>):MetaValue {
		return {key: key, text: value == null ? null : value ? "1" : "0"};
	}
}
