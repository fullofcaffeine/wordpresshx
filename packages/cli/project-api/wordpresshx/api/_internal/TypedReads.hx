package wordpresshx.api._internal;

import wordpresshx.api.Post;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostOrderBy;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;
import wordpresshx.api.SortOrder;
import wordpresshx.api.Term;

/**
	A post query with every name resolved: what `Posts.list` expands to,
	after the macro has read the post type, the taxonomy and the post meta
	field from their declarations. The other values are the author's own,
	null where left out.
**/
typedef ReadQuery = {
	/** The post type name, such as `task_board_task`, or `post` or `page`. */
	final postType:String;

	final status:Null<PostStatus>;
	final perPage:Null<Int>;
	final page:Null<Int>;
	final orderBy:Null<PostOrderBy>;
	final order:Null<SortOrder>;
	final search:Null<String>;

	/** The taxonomy name of the term filter; it applies only when `term` is not null. */
	final taxonomy:String;

	/** The slug of the term filter, or null for no term filter. */
	final term:Null<String>;

	/** The post meta filter, or null for none. */
	final meta:Null<MetaMatch>;
}

/**
	A post meta filter: the posts that store one of `values` under `key`,
	and with `orMissing` also those that store nothing under it, which read
	as the field's default.
**/
typedef MetaMatch = {
	final key:String;
	final values:Array<String>;
	final orMissing:Bool;
}

/**
	The functions that `Posts.find`, `Posts.list` and `Terms.forPost` expand
	to. They are public so that the expanded code can call them, and are not
	part of the API: they take names that the macros checked, which code
	that calls them directly would not have.

	Each has one signature in every compile. On PHP it calls the PHP backend
	(`wordpresshx.api._php.PhpTypedReads`); elsewhere it throws, as the other
	functions of `wordpresshx.api` do. The meta filters and the clamped
	values are plain Haxe on every target.
**/
@:noCompletion
final class TypedReads {
	/** The default of `perPage`, as for `Posts.query`'s `limit`. */
	public static inline final DEFAULT_PER_PAGE = 10;

	/** The post of `postType` with this id, with its meta read by `meta`, or null. */
	public static function find<T>(id:Int, postType:String, meta:Int->T):Null<PostOf<T>> {
		if (id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.find(id, postType, meta);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** A post or page of `postType`, `post` or `page`, with this id, or null. */
	public static function findCore(id:Int, postType:PostType):Null<Post> {
		final post = Posts.get(id);
		return post != null && post.type == postType ? post : null;
	}

	/** One page of posts of a post type of the plugin. */
	public static function list<T>(query:ReadQuery, meta:Int->T):PostList<PostOf<T>> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.list(query, meta);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** One page of posts or pages. */
	public static function listCore(query:ReadQuery):PostList<Post> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.listCore(query);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		The terms of `taxonomy` of the post, read again as `Posts.find` reads
		it: null when it is no longer such a post of one of `postTypes`, or
		when WordPress answers an error.
	**/
	public static function terms(taxonomy:String, postTypes:Array<String>, post:Null<{final id:Int;}>):Null<Array<Term>> {
		if (post == null || post.id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.terms(taxonomy, postTypes, post.id);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** A `String` meta value of the post, or `fallback`. */
	public static function text(postId:Int, key:String, fallback:String):String {
		#if php
		return wordpresshx.api._php.PhpTypedReads.text(postId, key, fallback);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** An `Int` meta value of the post, or `fallback`. */
	public static function number(postId:Int, key:String, fallback:Int):Int {
		#if php
		return wordpresshx.api._php.PhpTypedReads.number(postId, key, fallback);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** A `Bool` meta value of the post, or `fallback`. */
	public static function flag(postId:Int, key:String, fallback:Bool):Bool {
		#if php
		return wordpresshx.api._php.PhpTypedReads.flag(postId, key, fallback);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		The filter for a `String` field equal to `value`: the stored text
		itself. A post with no stored value reads as `fallback`, so it matches
		when `value` is `fallback`. Null for no filter.
	**/
	public static function textMatch(key:String, value:Null<String>, fallback:String):Null<MetaMatch> {
		return value == null ? null : {key: key, values: [value], orMissing: value == fallback};
	}

	/** The filter for an `Int` field equal to `value`: its canonical decimal text, as the generated sanitize callback stores it. */
	public static function numberMatch(key:String, value:Null<Int>, fallback:Int):Null<MetaMatch> {
		return value == null ? null : {key: key, values: [Std.string(value)], orMissing: value == fallback};
	}

	/**
		The filter for a `Bool` field equal to `value`: `"1"` for true, and
		for false both `"0"`, which the generated sanitize callback stores,
		and `""`, which WordPress stores for false without it.
	**/
	public static function flagMatch(key:String, value:Null<Bool>, fallback:Bool):Null<MetaMatch> {
		return value == null ? null : {key: key, values: value ? ["1"] : ["0", ""], orMissing: value == fallback};
	}

	/** `perPage`, from 1 to `Posts.MAX_LIMIT`; `DEFAULT_PER_PAGE` when null. */
	public static function perPage(value:Null<Int>):Int {
		final requested = value == null ? DEFAULT_PER_PAGE : value;
		return requested < 1 ? 1 : requested > Posts.MAX_LIMIT ? Posts.MAX_LIMIT : requested;
	}

	/** `page`, from 1; 1 when null. */
	public static function page(value:Null<Int>):Int {
		return value == null || value < 1 ? 1 : value;
	}

	/** How many pages of `perPage` posts `total` posts fill, rounded up, as WordPress's `max_num_pages`. */
	public static function pages(total:Int, perPage:Int):Int {
		return total < 1 ? 0 : Std.int((total - 1) / perPage) + 1;
	}
}
