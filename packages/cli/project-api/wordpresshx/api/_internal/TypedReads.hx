package wordpresshx.api._internal;

import wordpresshx.api.Post;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostOrderBy;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;
import wordpresshx.api.RenderedContent;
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

	/** The statuses; null for `Publish` alone. With an empty list, the list of posts is empty. */
	final status:Null<Array<PostStatus>>;

	/** The IDs of the posts that can be in the list; null for no filter. With an empty list, the list of posts is empty. */
	final ids:Null<Array<Int>>;

	/** The IDs of the posts to leave out; null for none. */
	final exclude:Null<Array<Int>>;

	/** Whether the list holds every post that matches. `perPage` and `page` are then null. */
	final all:Bool;

	final perPage:Null<Int>;
	final page:Null<Int>;
	final orderBy:Null<PostOrderBy>;
	final order:Null<SortOrder>;
	final search:Null<String>;

	/** The ID of the author; null for no filter. No user has one below 1, so the list is then empty. */
	final author:Null<Int>;

	/** The ID of the parent, 0 for the posts at the top; null for no filter. With one below 0, the list is empty. */
	final parent:Null<Int>;

	/** The taxonomy name of the term filter; it applies only when `term` is neither null nor empty. */
	final taxonomy:String;

	/** The slug of the term filter; null or `""` for none. */
	final term:Null<String>;

	/** The post meta filter, or null for none. */
	final meta:Null<MetaMatch>;
}

/**
	A post meta filter: the posts that store one of `values` under `key`,
	and with `orMissing` also those that store nothing under it, which read
	as the field's default. A closed set reads every other word as its default
	too, so the filter by it gives `others`, the set's other words, and matches
	the posts that store none of them.
**/
typedef MetaMatch = {
	final key:String;
	final values:Array<String>;
	final orMissing:Bool;
	final others:Null<Array<String>>;
}

/**
	What `Posts.find` finds a post by in place of its ID: a slug, or a post
	meta value, with the default of its field. A null value finds nothing.
**/
typedef PostKey = {
	final slug:Null<String>;
	final meta:Null<MetaMatch>;
	final fallback:Null<String>;
}

/*
	(Plain comments from here on: Haxe would copy a doc comment into the PHP of every plugin that reads posts.)

	The functions that the reads of `Posts` and `Terms.forPost` expand
	to. `checked`, or `Unchecked` in a name, tells whether the current user
	must be allowed to read the post. The reads are private: they take names that the macros checked, so
	only the expanded calls reach them, through `@:privateAccess`. The meta
	filters and the clamped values are public, plain functions of their
	arguments.

	Each has one signature in every compile. On PHP it calls the PHP backend
	(`wordpresshx.api._php.PhpTypedReads`); elsewhere it throws, as the other
	functions of `wordpresshx.api` do. The meta filters and the clamped
	values are plain Haxe on every target.
 */
@:noCompletion
final class TypedReads {
	/* The default of `perPage`, as in WordPress. */
	public static inline final DEFAULT_PER_PAGE = 10;

	/*
		What a macro writes for a call of the API in the browser script's
		compile, where only its type counts. The macro writes a call, and no
		`throw`: Haxe 4.3.7 stops with `Invalid_argument("List.map2")`, without a
		position, at a `throw` that is a value in an object with another value
		after it.
	 */
	static function unavailable<T>(problem:String):T {
		throw new haxe.exceptions.NotImplementedException(problem);
	}

	/* The post of `postType` with this id, with its meta read by `meta`, or null. */
	static function find<T>(id:Int, postType:String, meta:Int->T):Null<PostOf<T>> {
		if (id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.find(id, postType, meta);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A post or page of `postType`, `post` or `page`, with this id, or null. */
	static function findCore(id:Int, postType:PostType):Null<Post> {
		if (id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.findCore(id, postType);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The post of `postType` with this ID, whoever may read it. */
	static function findUnchecked<T>(id:Int, postType:String, meta:Int->T):Null<PostOf<T>> {
		if (id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.findUnchecked(id, postType, wordpresshx.api._php.PhpTypedReads.typedPost(meta));
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The post or page with this ID, whoever may read it. */
	static function findCoreUnchecked(id:Int, postType:PostType):Null<Post> {
		if (id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.findUnchecked(id, postType.toString(), wordpresshx.api._php.PhpTypedReads.corePost);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The oldest post of `postType` that `key` finds. */
	static function findBy<T>(key:PostKey, postType:String, meta:Int->T, checked:Bool):Null<PostOf<T>> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.findBy(key, postType, wordpresshx.api._php.PhpTypedReads.typedPost(meta), checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The oldest post or page that `key` finds. */
	static function findCoreBy(key:PostKey, postType:PostType, checked:Bool):Null<Post> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.findBy(key, postType.toString(), wordpresshx.api._php.PhpTypedReads.corePost, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* WordPress takes zero to mean the current post, which can be a different one. */
	static function editUrl(id:Int, postType:String):String {
		if (id < 1 || postType == "") {
			return "";
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.editUrl(id, postType);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The stored content of the post of one of `postTypes`, or null. */
	static function storedContent(post:Null<{final id:Int;}>, postTypes:Array<String>, checked:Bool):Null<String> {
		if (post == null || post.id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpPostContent.stored(post.id, postTypes, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The rendered content of the post of one of `postTypes`, or null. */
	static function renderedContent(post:Null<{final id:Int;}>, postTypes:Array<String>):Null<RenderedContent> {
		if (post == null || post.id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpPostContent.rendered(post.id, postTypes);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A list of posts of a post type of the plugin, whoever may read them. */
	static function listUnchecked<T>(query:ReadQuery, meta:Int->T):Array<PostOf<T>> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.listUnchecked(query, wordpresshx.api._php.PhpTypedReads.typedPost(meta));
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A list of posts or pages, whoever may read them. */
	static function listCoreUnchecked(query:ReadQuery):Array<Post> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.listUnchecked(query, wordpresshx.api._php.PhpTypedReads.corePost);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A list of posts of a post type of the plugin. */
	static function list<T>(query:ReadQuery, meta:Int->T):Array<PostOf<T>> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.list(query, meta);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A list of posts or pages. */
	static function listCore(query:ReadQuery):Array<Post> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.listCore(query);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The same, with the number of all the posts that match. */
	static function listWithTotal<T>(query:ReadQuery, meta:Int->T):PostList<PostOf<T>> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.listWithTotal(query, meta);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	static function listCoreWithTotal(query:ReadQuery):PostList<Post> {
		#if php
		return wordpresshx.api._php.PhpTypedReads.listCoreWithTotal(query);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/*
		The terms of `taxonomy` of the post, read again as `Posts.find` reads
		it: null when it is no longer such a post of one of `postTypes`, or
		when WordPress answers an error.
	 */
	static function terms(taxonomy:String, postTypes:Array<String>, post:Null<{final id:Int;}>):Null<Array<Term>> {
		if (post == null || post.id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpTypedReads.terms(taxonomy, postTypes, post.id);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A `String` meta value of the post, or `fallback`. */
	static function text(postId:Int, key:String, fallback:String):String {
		#if php
		return wordpresshx.api._php.PhpTypedReads.text(postId, key, fallback);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* An `Int` meta value of the post, or `fallback`. */
	static function number(postId:Int, key:String, fallback:Int):Int {
		#if php
		return wordpresshx.api._php.PhpTypedReads.number(postId, key, fallback);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* A `Bool` meta value of the post, or `fallback`. */
	static function flag(postId:Int, key:String, fallback:Bool):Bool {
		#if php
		return wordpresshx.api._php.PhpTypedReads.flag(postId, key, fallback);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The constant of a closed set whose word the post stores exactly, or `fallback`, one of `constants` too. */
	static function choice<T>(postId:Int, key:String, constants:Array<T>, fallback:T):T {
		final stored = text(postId, key, Std.string(fallback));
		for (constant in constants) {
			if (Std.string(constant) == stored) {
				return constant;
			}
		}
		return fallback;
	}

	/*
		The filter for a `String` field equal to `value`: the stored text
		itself. A post with no stored value reads as `fallback`, so it matches
		when `value` is `fallback`. Null for no filter.
	 */
	public static function textMatch(key:String, value:Null<String>, fallback:String):Null<MetaMatch> {
		return value == null ? null : {
			key: key,
			values: [value],
			orMissing: value == fallback,
			others: null
		};
	}

	/* The filter for an `Int` field equal to `value`: its canonical decimal text, as the generated sanitize callback stores it. */
	public static function numberMatch(key:String, value:Null<Int>, fallback:Int):Null<MetaMatch> {
		return value == null ? null : {
			key: key,
			values: [Std.string(value)],
			orMissing: value == fallback,
			others: null
		};
	}

	/*
		The filter for a `Bool` field equal to `value`: `"1"` for true, and
		for false both `"0"`, which the generated sanitize callback stores,
		and `""`, which WordPress stores for false without it.
	 */
	public static function flagMatch(key:String, value:Null<Bool>, fallback:Bool):Null<MetaMatch> {
		return value == null ? null : {
			key: key,
			values: value ? ["1"] : ["0", ""],
			orMissing: value == fallback,
			others: null
		};
	}

	/*
		The filter for a closed set equal to `value`: its word. Every post whose value is none of the other `constants` reads as
		`fallback`, so the filter by it matches them all. With one constant every post does, so there is no filter.
	 */
	public static function choiceMatch<T>(key:String, value:Null<T>, constants:Array<T>, fallback:T):Null<MetaMatch> {
		if (value == null || constants.length == 1) {
			return null;
		}
		final word = Std.string(value);
		final isFallback = word == Std.string(fallback);
		return {
			key: key,
			values: [word],
			orMissing: isFallback,
			others: isFallback ? [for (constant in constants) Std.string(constant)].filter(other -> other != word) : null
		};
	}

	/*
		The ID that a call gives for `author` or `parent`. The argument is no `Null<Int>`, so that Haxe refuses a
		value that can be null. A null can still arrive from code without null safety or from an extern. It must not read as no
		filter, so it becomes an ID that nothing has.
	 */
	public static function givenId(id:Int):Int {
		final given:Null<Int> = id;
		return given == null ? -1 : given;
	}

	/*
		The IDs that a call gives for `ids` or `exclude`, without those below 1, which no post has: WordPress would read -7 as 7.
		The argument is not null, as for `givenId`. A null that arrives all the same is no ID, so `ids` then finds nothing.
	 */
	public static function givenIds(ids:Array<Int>):Array<Int> {
		final given:Null<Array<Int>> = ids;
		return given == null ? [] : given.filter(id -> id >= 1);
	}

	/* The `status` of a call that names one, as a list; null for a null one, which is left out. */
	public static function oneStatus(status:Null<PostStatus>):Null<Array<PostStatus>> {
		return status == null ? null : [status];
	}

	/* `perPage`, from 1 to `Posts.MAX_PER_PAGE`; `DEFAULT_PER_PAGE` when null. */
	public static function perPage(value:Null<Int>):Int {
		final requested = value == null ? DEFAULT_PER_PAGE : value;
		return requested < 1 ? 1 : requested > Posts.MAX_PER_PAGE ? Posts.MAX_PER_PAGE : requested;
	}

	/* `page`, from 1; 1 when null. */
	public static function page(value:Null<Int>):Int {
		return value == null || value < 1 ? 1 : value;
	}

	/* How many pages of `perPage` posts `total` posts fill, rounded up, as WordPress's `max_num_pages`. */
	public static function pages(total:Int, perPage:Int):Int {
		return total < 1 ? 0 : Std.int((total - 1) / perPage) + 1;
	}
}
