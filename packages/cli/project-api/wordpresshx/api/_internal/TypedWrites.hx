package wordpresshx.api._internal;

import wordpresshx.api.Post;
import wordpresshx.api.PostCreate;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostRefusal;
import wordpresshx.api.PostRemoval;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostUpdate;
import wordpresshx.api._php.MoreFields;

/**
	One post meta value of a write: the key that the post type's class gives
	its field, and the value as text in the form that the generated sanitize
	callback takes and WordPress stores: an `Int`'s decimal text, and `"1"` or
	`"0"` for a `Bool`. A null text leaves the field as it is. `capability` is
	what `auth` of the post type asks for the field, or null: a new post has
	no ID yet with which WordPress could be asked.
**/
typedef MetaValue = {
	final key:String;
	final text:Null<String>;
	final capability:Null<String>;
}

/** The terms that a post gets in one taxonomy, by slug, in place of those it has; null leaves them as they are. */
typedef TermsValue = {
	final taxonomy:String;
	final slugs:Null<Array<String>>;
}

/** The values of a write, null or none for each that is left out. */
typedef PostValues = {
	final title:Null<String>;
	final content:Null<String>;
	final slug:Null<String>;
	final status:Null<PostStatus>;
	final terms:Array<TermsValue>;
	final meta:Array<MetaValue>;
	final more:Null<MoreFields>;
}

/*
	What the writes of `Posts` expand to. They are private, as the reads of
	`TypedReads` are: they take the names that the macro checked, so only the
	expanded calls reach them. `checked` asks whether the current user may.
 */
@:noCompletion
final class TypedWrites {
	/*
		The reason for a post that is not there: a checked write says no more
		than for one that the user may not change.
	 */
	public static function missing(checked:Bool):PostRefusal {
		return checked ? NotAllowed : NoSuchPost;
	}

	/* Write `values` to the post of `postType`, and read it again with `meta`. */
	static function update<T>(post:Null<{final id:Int;}>, postType:String, values:PostValues, meta:Int->T, checked:Bool):PostUpdate<PostOf<T>> {
		if (post == null || post.id < 1) {
			return Refused(missing(checked));
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.update(post.id, postType, values, wordpresshx.api._php.PhpTypedReads.typedPost(meta), checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Write `values` to a post or page of WordPress. */
	static function updateCore(post:Null<Post>, values:PostValues, checked:Bool):PostUpdate<Post> {
		// A record built by hand from decoded JSON can hold a type that no PostType names.
		if (post == null || post.id < 1 || (post.type != PostType.Post && post.type != PostType.Page)) {
			return Refused(missing(checked));
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.update(post.id, post.type.toString(), values, wordpresshx.api._php.PhpTypedReads.corePost, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Create a post of `postType` with `values`, and read it with `meta`. */
	static function create<T>(postType:String, values:PostValues, meta:Int->T, checked:Bool):PostCreate<PostOf<T>> {
		#if php
		return wordpresshx.api._php.PhpTypedWrites.create(postType, values, wordpresshx.api._php.PhpTypedReads.typedPost(meta), checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Create a post or page of WordPress with `values`. */
	static function createCore(postType:String, values:PostValues, checked:Bool):PostCreate<Post> {
		#if php
		return wordpresshx.api._php.PhpTypedWrites.create(postType, values, wordpresshx.api._php.PhpTypedReads.corePost, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Move the post of one of `postTypes` to the trash. */
	static function trash(post:Null<{final id:Int;}>, postTypes:Array<String>, checked:Bool):PostRemoval {
		if (post == null || post.id < 1) {
			return Refused(missing(checked));
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.trash(post.id, postTypes, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Delete the post of one of `postTypes`, past the trash. */
	static function deletePermanently(post:Null<{final id:Int;}>, postTypes:Array<String>, checked:Bool):PostRemoval {
		if (post == null || post.id < 1) {
			return Refused(missing(checked));
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.deletePermanently(post.id, postTypes, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Move the post of `postType` back from the trash, and read it with `meta`. */
	static function restore<T>(postId:Int, postType:String, meta:Int->T, checked:Bool):PostUpdate<PostOf<T>> {
		// WordPress takes 0 for the post of the page that it shows.
		if (postId < 1) {
			return Refused(missing(checked));
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.restore(postId, postType, wordpresshx.api._php.PhpTypedReads.typedPost(meta), checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* Move a post or page of WordPress back from the trash. */
	static function restoreCore(postId:Int, postType:String, checked:Bool):PostUpdate<Post> {
		// WordPress takes 0 for the post of the page that it shows.
		if (postId < 1) {
			return Refused(missing(checked));
		}
		#if php
		return wordpresshx.api._php.PhpTypedWrites.restore(postId, postType, wordpresshx.api._php.PhpTypedReads.corePost, checked);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The fields of a write that `PostValues` does not name; null for one that is left out. */
	public static function more(fields:Array<Null<MoreField>>):Null<MoreFields> {
		return #if php wordpresshx.api._php.PhpPostFields.of(fields) #else null #end;
	}

	/* `excerpt`, unless it is null. */
	public static function excerpt(value:Null<String>):Null<MoreField> {
		return #if php value == null ? null : new wordpresshx.api._php.PhpExcerptField(value) #else null #end;
	}

	/* `date`, unless it is null or no date, which both leave the post's own. */
	public static function date(value:Null<PostDate>):Null<MoreField> {
		return #if php value == null || value == PostDate.none() ? null : new wordpresshx.api._php.PhpDateField(value) #else null #end;
	}

	/* `author`, unless it is null. */
	public static function author(value:Null<Int>):Null<MoreField> {
		return #if php value == null ? null : new wordpresshx.api._php.PhpAuthorField(value) #else null #end;
	}

	/* `parent`, unless it is null. */
	public static function parent(value:Null<Int>):Null<MoreField> {
		return #if php value == null ? null : new wordpresshx.api._php.PhpParentField(value) #else null #end;
	}

	/* `featuredImage`, unless it is null. */
	public static function featuredImage(value:Null<Int>):Null<MoreField> {
		return #if php value == null ? null : new wordpresshx.api._php.PhpImageField(value) #else null #end;
	}

	/* A `String` field's value. */
	public static function text(key:String, value:Null<String>, capability:Null<String>):MetaValue {
		return {key: key, text: value, capability: capability};
	}

	/* The value of a field that holds a closed set: its word. */
	public static function choice<T>(key:String, value:Null<T>, capability:Null<String>):MetaValue {
		return {key: key, text: value == null ? null : Std.string(value), capability: capability};
	}

	/* An `Int` field's value. */
	public static function number(key:String, value:Null<Int>, capability:Null<String>):MetaValue {
		return {key: key, text: value == null ? null : Std.string(value), capability: capability};
	}

	/* A `Bool` field's value. */
	public static function flag(key:String, value:Null<Bool>, capability:Null<String>):MetaValue {
		return {key: key, text: value == null ? null : value ? "1" : "0", capability: capability};
	}
}
