package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import php.NativeIndexedArray;

/**
	A PHP value of unknown type, as a WordPress function or a public
	property gives it. It is an opaque handle: no Haxe code creates one, and
	only the narrowing steps below read it.

	The PHP backend narrows every such value in one of these ways, and in no
	other:

	- text: `is_string`, then `strval`, whose PHP return type is `string`;
	- integer: `is_int`, then `intval`, whose PHP return type is `int`, then
	  a check that the integer fits Haxe's 32-bit `Int` (PHP's `int` holds 64
	  bits, so the check sees the exact value);
	- array: `is_array`, then `array_values`, whose PHP return type is a list;
	- post: `Std.downcast(value, WpPost)`, which stock Haxe compiles to
	  `$value instanceof \WP_Post ? $value : null`, a checked conversion with
	  the type `Null<WpPost>`;
	- a post's property: `get_object_vars`, then `array_key_exists` before
	  the read, so a property that other code unset reads as null instead of
	  raising PHP's undefined-property warning;
	- an enum abstract such as `PostType`: text first, then a `switch` over
	  the abstract's closed set of values; any other text is rejected.

	Every extern below that a filter, the object cache or another plugin can
	influence returns `NativeValue`: `get_posts`, `get_post`, `get_option`
	and each `WP_Post` property that `get_object_vars` returns.
**/
extern class NativeValue {}

/**
	WordPress's `WP_Post`, only for the `instanceof` check. Its properties are
	public, so other code can store a value of another type in them, or unset
	them; they are read through `get_object_vars`.
**/
@:native("WP_Post")
extern class WpPost extends NativeValue {}

/** The PHP and WordPress functions the PHP backend calls, as global PHP functions. */
@:phpGlobal
extern class Native {
	/** `get_posts`: the posts a WP_Query with these arguments finds. Every argument is a string, as WP_Query accepts. */
	static function get_posts(args:NativeAssocArray<String>):NativeValue;

	/** `get_post`: the post with this id, or null. */
	static function get_post(id:Int):NativeValue;

	/** `get_option`: the stored value, or `fallback` when the option does not exist. */
	static function get_option(option:String, fallback:String):NativeValue;

	/** `current_user_can` with an object id, for a meta capability such as `read_post`. WordPress returns a bool. */
	static function current_user_can(capability:String, objectId:Int):Bool;

	/** The object's public properties that are set, by name. */
	static function get_object_vars(object:WpPost):NativeAssocArray<NativeValue>;

	static function array_key_exists(key:String, array:NativeAssocArray<NativeValue>):Bool;

	static function is_string(value:NativeValue):Bool;
	static function is_int(value:NativeValue):Bool;
	static function is_array(value:NativeValue):Bool;

	/** The string itself; call it only after `is_string`. */
	static function strval(value:NativeValue):String;

	/** The integer itself; call it only after `is_int`. */
	static function intval(value:NativeValue):Int;

	/** The array's values in order; call it only after `is_array`. */
	static function array_values(value:NativeValue):NativeIndexedArray<NativeValue>;
}
#end
