package wordpresshx.api._php;

#if php
import haxe.extern.EitherType;
import haxe.extern.Rest;
import php.NativeAssocArray;
import php.NativeIndexedArray;
import wordpresshx.api.RenderedContent;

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
	  the type `Null<WpPost>`; a term likewise with `WpTerm`, and a post type,
	  a taxonomy and the capabilities of either with `WpPostType`,
	  `WpTaxonomy` and `WpCapabilities`;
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

/** WordPress's `WP_Error`. Its codes are what other code gave it, of any type. */
@:native("WP_Error")
extern class WpError extends NativeValue {
	/** The first code, or `""` for an error without one. */
	function get_error_code():NativeValue;
}

/**
	WordPress's `WP_Query`, which runs the query in its constructor or, when
	that gets no argument, in `query`. Its
	public properties, which a `pre_get_posts` action or a filter can change,
	are read through `get_object_vars`.
**/
@:native("WP_Query")
extern class WpQuery extends NativeValue {
	function new(args:NativeAssocArray<QueryArg>);

	/** Runs the query, and gives its posts. */
	function query(args:NativeAssocArray<QueryArg>):NativeValue;
}

/** WordPress's database, `$wpdb`. */
@:native("wpdb")
extern class WpDatabase extends NativeValue {
	/** The name of the table of posts, with the site's prefix. */
	final posts:NativeValue;
}

/** WordPress's `WP_Post_Type`, only for the `instanceof` check, as for `WpPost`. */
@:native("WP_Post_Type")
extern class WpPostType extends NativeValue {}

/** WordPress's `WP_Taxonomy`, only for the `instanceof` check, as for `WpPost`. */
@:native("WP_Taxonomy")
extern class WpTaxonomy extends NativeValue {}

/** The `cap` of a post type or a taxonomy: an object whose properties name the capability for each act, such as `publish_posts`. */
@:native("stdClass")
extern class WpCapabilities extends NativeValue {}

/** The constants of WordPress that the PHP backend reads. */
@:phpGlobal
extern class WpConstants {
	/** How many days a post stays in the trash; 0, or another empty value, for no trash. `wp-config.php` can set any value. */
	static final EMPTY_TRASH_DAYS:NativeValue;
}

/**
	A value in the arguments of WP_Query or `wp_insert_post`: a PHP string, int, bool or array. It is
	an opaque handle that only the conversions of `Native` below make, each a
	PHP function that returns its argument with the same value: `strval` of a
	string, `intval` of an int, `boolval` of a bool, `array_values` of a list
	and `array_merge` of one array with string keys.
**/
extern class QueryArg {}

/** A value that a hook contract can pass. PHP gets it as it is. */
typedef HookArgument = EitherType<String, EitherType<Int, Bool>>;

/**
	A callback of `update_post_metadata` or `add_post_metadata`: null, or the
	answer that another filter gave in place of the write; the post id; the
	meta key; and the sanitized value.
**/
typedef MetaWriteFilter = (check:Null<NativeValue>, objectId:NativeValue, metaKey:NativeValue, value:NativeValue) -> Null<NativeValue>;

/** A callback of `posts_where`: the conditions of a query in SQL, and the `WP_Query` that they are for. */
typedef WhereFilter = (where:NativeValue, query:NativeValue) -> NativeValue;

/** The PHP and WordPress functions the PHP backend calls, as global PHP functions. */
@:phpGlobal
extern class Native {
	/** `get_post`: the post with this id, or null. */
	static function get_post(id:Int):NativeValue;

	/** `get_option`: the stored value, or `fallback` when the option does not exist. */
	static function get_option(option:String, fallback:String):NativeValue;

	/** `current_user_can` with an object id, for a meta capability such as `read_post`. WordPress returns a bool. */
	static function current_user_can(capability:String, objectId:Int):Bool;

	/** `current_user_can` for one meta key of an object, such as `edit_post_meta`, which asks the key's auth callback. */
	@:native("current_user_can") static function currentUserCanMeta(capability:String, objectId:Int, key:String):Bool;

	/** `current_user_can` for a capability of its own, not about one object, such as `publish_posts`. */
	@:native("current_user_can") static function currentUserCanAll(capability:String):Bool;

	/** `wp_insert_post`: the new post's id or, with `wpError`, a `WP_Error`. It takes slashed text. Without `afterHooks`, the caller runs `wp_after_insert_post`. */
	static function wp_insert_post(post:NativeAssocArray<QueryArg>, wpError:Bool, afterHooks:Bool):NativeValue;

	/** `wp_update_post`: `wp_insert_post` for the post `ID`, with the stored values of the fields that are left out. */
	static function wp_update_post(post:NativeAssocArray<QueryArg>, wpError:Bool, afterHooks:Bool):NativeValue;

	/** `wp_after_insert_post`: the action after a save with its terms and meta; `before` is the post before an update, null for a new one. */
	static function wp_after_insert_post(postId:Int, update:Bool, before:Null<NativeValue>):Void;

	/** `wp_trash_post`: the post, false or null, or whatever a filter answers in place of the move. */
	static function wp_trash_post(postId:Int):NativeValue;

	/** `wp_untrash_post`: the post, false or null, or whatever a filter answers in place of the move. */
	static function wp_untrash_post(postId:Int):NativeValue;

	/** `is_post_type_hierarchical`: whether posts of the type have a parent. */
	static function is_post_type_hierarchical(postType:String):Bool;

	/** `is_post_type_viewable`: whether each post of the type has a page of its own on the site. */
	static function is_post_type_viewable(postType:String):Bool;

	/** `post_type_supports`: whether posts of the type have the feature, such as `thumbnail`. */
	static function post_type_supports(postType:String, feature:String):Bool;

	/** `get_post_ancestors`: the IDs of the posts above this one, the nearest first. It ends at a post that it saw before. */
	static function get_post_ancestors(postId:Int):NativeIndexedArray<NativeValue>;

	/** `get_userdata`: the user, or false. */
	static function get_userdata(userId:Int):NativeValue;

	/** `cache_users`: reads the users and their meta into the cache, those that it does not have yet. */
	static function cache_users(userIds:NativeIndexedArray<Int>):Void;

	/** `get_the_author_meta`: one field of a user, as the template tags print it. */
	static function get_the_author_meta(field:String, userId:Int):NativeValue;

	/** `_prime_post_caches`: reads the posts into the cache, those that it does not have yet, with their terms and meta when asked. */
	static function _prime_post_caches(ids:NativeIndexedArray<Int>, terms:Bool, meta:Bool):Void;

	/** `get_post_thumbnail_id`: the ID of the featured image, 0 for none, or false. */
	static function get_post_thumbnail_id(postId:Int):NativeValue;

	/** `get_the_post_thumbnail`: the `<img>` of the featured image, as a theme prints it. */
	static function get_the_post_thumbnail(postId:Int, size:String):NativeValue;

	/** `wp_get_attachment_image_src`: the URL, the width and the height of an image in this size, or false. */
	static function wp_get_attachment_image_src(attachmentId:Int, size:String):NativeValue;

	/** PHP's `strip_tags`. */
	static function strip_tags(text:String):String;

	/** `user_can`: whether the user has the capability; false for a user who does not exist. */
	static function user_can(userId:Int, capability:String):Bool;

	/** `wp_get_attachment_image`: the `<img>` of an attachment, or `""` for one without a picture. */
	static function wp_get_attachment_image(attachmentId:Int, size:String):NativeValue;

	/** `set_post_thumbnail`: the answer of `update_post_meta` or `delete_post_meta`. */
	static function set_post_thumbnail(postId:Int, attachmentId:Int):NativeValue;

	/** `delete_post_thumbnail`: false also for a post without one. */
	static function delete_post_thumbnail(postId:Int):NativeValue;

	/** `wp_delete_post`: the post, false or null, or whatever a filter answers in place of the deletion; `force` passes the trash. */
	static function wp_delete_post(postId:Int, force:Bool):NativeValue;

	/** `wp_set_object_terms`: the term taxonomy ids, or a `WP_Error`. The terms, by id, replace those that the object has. */
	static function wp_set_object_terms(objectId:Int, terms:NativeIndexedArray<Int>, taxonomy:String):NativeValue;

	/** `is_object_in_term`: whether the object has the term, or a `WP_Error`. */
	static function is_object_in_term(objectId:Int, taxonomy:String, termId:Int):NativeValue;

	/** `get_term_by`: the term, or false. It takes text without slashes. */
	static function get_term_by(field:String, value:String, taxonomy:String):NativeValue;

	/** `is_object_in_taxonomy`: whether posts of the type have the taxonomy, which then is registered. */
	static function is_object_in_taxonomy(postType:String, taxonomy:String):Bool;

	/** `sanitize_title`: the text as `wp_insert_post` makes a slug of it. */
	static function sanitize_title(title:String):NativeValue;

	/** `sanitize_key`: only the lowercase letters, digits, `_` and `-` of a text or a number, and `""` for anything else. */
	static function sanitize_key(key:NativeValue):NativeValue;

	/** `sanitize_meta`: the value as WordPress would store it, after the sanitize callback of the key. It takes text without slashes. */
	static function sanitize_meta(key:String, value:String, objectType:String, objectSubtype:String):NativeValue;

	/** `post_password_required`: whether the visitor still has to give the password of the post; false for a post without one. */
	static function post_password_required(postId:Int):Bool;

	/** `setup_postdata`: sets what the template tags of the Loop read, from the post. */
	static function setup_postdata(post:NativeValue):Bool;

	/** `apply_filters` of a text. */
	static function apply_filters(hook:String, value:String):NativeValue;

	/** `apply_filters` of a text of a post, with the `WP_Post`. */
	@:native("apply_filters") static function filterOfPost(hook:String, value:String, post:NativeValue):NativeValue;

	/** `apply_filters` of the plugin's own filter, with the arguments that its contract lists, each checked against it (`FireMacros`). */
	@:native("apply_filters") static function applyFilters(hook:String, arguments:Rest<HookArgument>):NativeValue;

	/** `do_action` of the plugin's own action, as `applyFilters`. */
	@:native("do_action") static function doAction(hook:String, arguments:Rest<HookArgument>):Void;

	/** `_doing_it_wrong`: reports a mistake of the site's code when `WP_DEBUG` is on. WordPress leaves out an empty version. */
	static function _doing_it_wrong(function_name:String, message:String, version:String):Void;

	/** `gettype`: the name of the value's type, such as `array` or `NULL`. */
	static function gettype(value:NativeValue):String;

	/** Text that the filters of WordPress gave, the same string. What makes it safe to print is `PhpRenderedContent`, not this type. */
	@:native("strval") static function renderedContent(html:String):RenderedContent;

	/** `did_action`: how often the action has run. */
	static function did_action(hook:String):Int;

	/** `get_post_type_object`: the post type, or null. */
	static function get_post_type_object(postType:String):NativeValue;

	/** `get_taxonomy`: the taxonomy, or false. */
	static function get_taxonomy(taxonomy:String):NativeValue;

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

	/** `add_filter` of `posts_where`. */
	@:native("add_filter") static function addWhereFilter(hook:String, callback:WhereFilter, priority:Int, acceptedArgs:Int):Bool;

	/** `remove_filter` of the same function value. */
	@:native("remove_filter") static function removeWhereFilter(hook:String, callback:WhereFilter, priority:Int):Bool;

	/** The object's public properties that are set, by name. */
	static function get_object_vars(object:WpPost):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of a query: its public properties that are set, by name. */
	@:native("get_object_vars") static function queryFields(query:WpQuery):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of a term: its public properties that are set, by name. */
	@:native("get_object_vars") static function termFields(term:WpTerm):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of a post type, by name. */
	@:native("get_object_vars") static function typeFields(type:WpPostType):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of a taxonomy, by name. */
	@:native("get_object_vars") static function taxonomyFields(taxonomy:WpTaxonomy):NativeAssocArray<NativeValue>;

	/** `get_object_vars` of the capabilities of a post type or a taxonomy: the name for each act. */
	@:native("get_object_vars") static function capabilityFields(capabilities:WpCapabilities):NativeAssocArray<NativeValue>;

	/** `metadata_exists`: whether an object has a row for the key, also one whose value reads as null. */
	static function metadata_exists(metaType:String, objectId:Int, key:String):Bool;

	/** `wp_cache_delete` for one object, such as the group `post_meta`, which holds a post's stored meta. */
	static function wp_cache_delete(objectId:Int, group:String):Bool;

	/** `get_metadata_raw`: the stored value of one key of an object, without the registered default; null when there is none. */
	static function get_metadata_raw(metaType:String, objectId:Int, key:String, single:Bool):NativeValue;

	/** `get_post_field`: one column of a post, `""` when there is no post. */
	static function get_post_field(field:String, id:Int, context:String):NativeValue;

	/** The filtered edit link, or null for a post the user cannot edit. Check the result before using it as text. */
	static function get_edit_post_link(post:WpPost, context:String):NativeValue;

	/** `get_permalink`: the post's URL, or false. */
	static function get_permalink(id:Int):NativeValue;

	/** `get_gmt_from_date`: a local date and time of the site as UTC, in the same format. */
	static function get_gmt_from_date(date:String):NativeValue;

	/** `get_date_from_gmt`: a UTC date and time on the site's clock, in this format or `Y-m-d H:i:s`. */
	static function get_date_from_gmt(date:String, ?format:String):NativeValue;

	/** `preg_replace` of one pattern in one text: the text, or null for a text that PCRE does not take. */
	static function preg_replace(pattern:String, replacement:String, subject:String):NativeValue;

	/** `strtotime`: the seconds since 1970, or false. */
	static function strtotime(text:String):NativeValue;

	/** `gmdate`: the moment in UTC in this format. */
	static function gmdate(format:String, seconds:Int):String;

	/** `time`: now, in seconds since 1970. */
	static function time():Int;

	/** `wp_date`: the moment in this format, in the site's time zone and language, or false. */
	static function wp_date(format:String, seconds:Int):NativeValue;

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

	/** Whether PHP takes a value of any type for true. */
	@:native("boolval") static function truthy(value:NativeValue):Bool;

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

	/** The text that a filter returns, the same string. */
	@:native("strval") static function filteredText(value:String):NativeValue;

	/** The string itself; call it only after `is_string`. */
	static function strval(value:NativeValue):String;

	/** The integer itself; call it only after `is_int`. */
	static function intval(value:NativeValue):Int;

	/** The array's values in order; call it only after `is_array`. */
	static function array_values(value:NativeValue):NativeIndexedArray<NativeValue>;
}
#end
