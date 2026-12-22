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
	- boolean: `is_bool`, then `boolval`, whose PHP return type is `bool`;
	- array: `is_array`, then `array_values`, whose PHP return type is a list,
	  or `array_merge` of it alone, which keeps its string keys;
	- post: `Std.downcast(value, WpPost)`, which stock Haxe compiles to
	  `$value instanceof \WP_Post ? $value : null`, a checked conversion with
	  the type `Null<WpPost>`; a term likewise with `WpTerm`;
	- a post's, a term's or a query's property: `get_object_vars`, then
	  `array_key_exists` before the read, so a property that other code unset
	  reads as null instead of raising PHP's undefined-property warning;
	- an enum abstract such as `PostType`: text first, then a `switch` over
	  the abstract's closed set of values; any other text is rejected.

	Every extern below that a filter, the object cache or another plugin can
	influence returns `NativeValue`: `get_posts`, `get_post`, `get_option`,
	`get_metadata_raw`, `get_permalink`, `get_the_terms`, the date functions,
	and each property of a `WP_Post`, a `WP_Term` or a `WP_Query` that
	`get_object_vars` returns.
**/
extern class NativeValue {}

/**
	WordPress's `WP_Post`, only for the `instanceof` check. Its properties are
	public, so other code can store a value of another type in them, or unset
	them; they are read through `get_object_vars`.
**/
@:native("WP_Post")
extern class WpPost extends NativeValue {}

/** WordPress's `WP_Term`, only for the `instanceof` check; its properties are read through `get_object_vars`, as a post's are. */
@:native("WP_Term")
extern class WpTerm extends NativeValue {}

/**
	WordPress's `WP_Query`, which runs the query in its constructor. Its
	public properties, which a `pre_get_posts` action or a filter can change,
	are read through `get_object_vars`.
**/
@:native("WP_Query")
extern class WpQuery {
	function new(args:NativeAssocArray<QueryArg>);
}

/**
	A value in WP_Query's arguments: a PHP string, int, bool or array. It is
	an opaque handle that only the conversions of `Native` below make, each a
	PHP function that returns its argument with the same value: `strval` of a
	string, `intval` of an int, `boolval` of a bool, `array_values` of a list
	and `array_merge` of one array with string keys.
**/
extern class QueryArg {}

/**
	A callback of `update_post_metadata` or `add_post_metadata`: null, or the
	answer that another filter gave in place of the write; the post id; the
	meta key; and the sanitized value.
**/
typedef MetaWriteFilter = (check:Null<NativeValue>, objectId:NativeValue, metaKey:NativeValue, value:NativeValue) -> Null<NativeValue>;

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

	/** `current_user_can` for one meta key of an object, such as `edit_post_meta`, which asks the key's auth callback. */
	@:native("current_user_can") static function currentUserCanMeta(capability:String, objectId:Int, key:String):Bool;

	/** `update_post_meta`: true, the new row's id, or false for a failure and for a value that is stored already. It takes slashed text. */
	static function update_post_meta(postId:Int, key:String, value:String):NativeValue;

	/** `add_post_meta`: the new row's id, or false, also when `unique` is true and the post has a row for the key. It takes slashed text. */
	static function add_post_meta(postId:Int, key:String, value:String, unique:Bool):NativeValue;

	/** `wp_slash`: the text with the slashes that the meta functions remove. */
	static function wp_slash(value:String):String;

	/** `add_filter`, for the filters before a meta write. */
	static function add_filter(hook:String, callback:MetaWriteFilter, priority:Int, acceptedArgs:Int):Bool;

	/** `remove_filter` of the same function value. */
	static function remove_filter(hook:String, callback:MetaWriteFilter, priority:Int):Bool;

	/** The object's public properties that are set, by name. */
	static function get_object_vars(object:WpPost):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of a query: its public properties that are set, by name. */
	@:native("get_object_vars") static function queryFields(query:WpQuery):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of a term: its public properties that are set, by name. */
	@:native("get_object_vars") static function termFields(term:WpTerm):NativeAssocArray<NativeValue>;

	/** `metadata_exists`: whether an object has a row for the key, also one whose value reads as null. */
	static function metadata_exists(metaType:String, objectId:Int, key:String):Bool;

	/** `wp_cache_delete` for one object, such as the group `post_meta`, which holds a post's stored meta. */
	static function wp_cache_delete(objectId:Int, group:String):Bool;

	/** `get_metadata_raw`: the stored value of one key of an object, without the registered default; null when there is none. */
	static function get_metadata_raw(metaType:String, objectId:Int, key:String, single:Bool):NativeValue;

	/** `get_permalink`: the post's URL, or false. */
	static function get_permalink(id:Int):NativeValue;

	/** `get_gmt_from_date`: a local date and time of the site as UTC, in the same format. */
	static function get_gmt_from_date(date:String):NativeValue;

	/** `mysql_to_rfc3339`: a database date and time as `Y-m-d\TH:i:s`, or false. */
	static function mysql_to_rfc3339(date:String):NativeValue;

	/** `get_the_terms`: the post's terms of a taxonomy, false for none, or a `WP_Error`. */
	static function get_the_terms(id:Int, taxonomy:String):NativeValue;

	/** `post_type_exists`: whether the post type is registered. */
	static function post_type_exists(postType:String):Bool;

	/** `taxonomy_exists`: whether the taxonomy is registered. */
	static function taxonomy_exists(taxonomy:String):Bool;

	/** `get_current_user_id`: the current user's id, 0 for a visitor. */
	static function get_current_user_id():Int;

	/** The entries of an array by key, its string keys kept; call it only after `is_array`. */
	@:native("array_merge") static function arrayEntries(value:NativeValue):NativeAssocArray<NativeValue>;

	/** `is_wp_error`: whether the value is a `WP_Error`. */
	static function is_wp_error(value:NativeValue):Bool;

	static function is_bool(value:NativeValue):Bool;

	/** The bool itself; call it only after `is_bool`. */
	@:native("boolval") static function boolValue(value:NativeValue):Bool;

	/** A string argument of WP_Query, the same string. */
	@:native("strval") static function textArg(value:String):QueryArg;

	/** An int argument of WP_Query, the same int. */
	@:native("intval") static function intArg(value:Int):QueryArg;

	/** A bool argument of WP_Query, the same bool. */
	@:native("boolval") static function boolArg(value:Bool):QueryArg;

	/** A list argument of WP_Query, the same items. */
	@:native("array_values") static function listArg(values:NativeIndexedArray<QueryArg>):QueryArg;

	/** An argument of WP_Query that maps names to values, the same entries. */
	@:native("array_merge") static function mapArg(entries:NativeAssocArray<QueryArg>):QueryArg;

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
