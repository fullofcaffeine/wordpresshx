package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpPostField;
import wordpresshx.api._php.PhpTypedReads;

/**
	`author`, a user's ID. For another author than the current user, WordPress's
	REST API asks for `edit_others_posts` of the post type, and its editors
	offer only the users who have `edit_posts` of it.
**/
@:access(wordpresshx.api._php.PhpTypedWrites)
@:access(wordpresshx.api._php.PhpTypedReads)
final class PhpAuthorField extends PhpPostField {
	final author:Int;

	public function new(author:Int) {
		this.author = author;
	}

	/** Writing meta to a new private post of another author also needs `edit_private_posts`, which WordPress asks only once the post is there. */
	override public function allowed(write:PostWrite):Bool {
		return author == Native.get_current_user_id()
			|| (PhpTypedWrites.typeAllows(write.postType, "edit_others_posts")
				&& (write.postId > 0
					|| write.status != Private
					|| !write.meta
					|| PhpTypedWrites.typeAllows(write.postType, "edit_private_posts")));
	}

	override public function wrong(write:PostWrite):Null<PostRefusal> {
		if (author < 1 || !Native.truthy(Native.get_userdata(author))) {
			return WrongAuthor;
		}
		final capability = PhpTypedWrites.typeCapability(write.postType, "edit_posts");
		return write.checked
			&& author != Native.get_current_user_id()
			&& (capability == "" || !Native.user_can(author, capability)) ? WrongAuthor : null;
	}

	override public function fill(post:NativeAssocArray<QueryArg>):NativeAssocArray<QueryArg> {
		post["post_author"] = Native.intArg(author);
		return post;
	}

	override public function held(post:PostRow):Bool {
		return PhpTypedReads.scalar(PhpPosts.field(post.fields, "post_author")) == Std.string(author);
	}
}
#end
