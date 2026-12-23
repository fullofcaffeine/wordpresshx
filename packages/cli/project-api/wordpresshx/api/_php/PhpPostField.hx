package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.PostRefusal;
import wordpresshx.api.PostStatus;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpTypedReads;

/** What a field asks about the write that it is part of. */
typedef PostWrite = {
	/** 0 for a new post. */
	final postId:Int;

	final postType:String;

	/** The status that the post has afterwards. */
	final status:PostStatus;

	/** Whether the write sets post meta. */
	final meta:Bool;

	final checked:Bool;
}

/**
	A field of a post beyond those of `PostValues`: a write calls `allowed`,
	then `wrong`, and only then writes, with `fill` or `store`. A plugin has
	the code only of the fields that it writes.
**/
class PhpPostField {
	/** Whether it is a column of the post, so that setting it is a save. */
	public function saved():Bool {
		return true;
	}

	/** Whether it is a date, which the status `Future` needs. */
	public function dates():Bool {
		return false;
	}

	/** Whether the current user may write it, beside the post itself. */
	public function allowed(write:PostWrite):Bool {
		return true;
	}

	/** Why nobody may write this value, or null. */
	public function wrong(write:PostWrite):Null<PostRefusal> {
		return null;
	}

	/** The arguments of `wp_insert_post` with this one, slashed. PHP passes an array by value, so a change of `post` itself is lost. */
	public function fill(post:NativeAssocArray<QueryArg>):NativeAssocArray<QueryArg> {
		return post;
	}

	/** Write what is no column, once the post is there; whether WordPress holds it. */
	public function store(postId:Int):Bool {
		return true;
	}

	/** Whether the post has it, read again after the write. */
	public function held(post:PostRow):Bool {
		return true;
	}
}
#end
