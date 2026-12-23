package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpPostField;
import wordpresshx.api._php.PhpTypedReads;

/**
	`parent`: a post of the same hierarchical type that the user may read, or 0
	for none. A post that is its own parent, or below itself, is refused, where
	WordPress would store no parent without a word.
**/
@:access(wordpresshx.api._php.PhpTypedReads)
final class PhpParentField extends PhpPostField {
	final parent:Int;

	public function new(parent:Int) {
		this.parent = parent;
	}

	override public function wrong(write:PostWrite):Null<PostRefusal> {
		if (!Native.is_post_type_hierarchical(write.postType)) {
			return WrongParent;
		}
		if (parent == 0) {
			return null;
		}
		final stored = Native.get_post(parent);
		final found = parent > 0 ? (write.checked ? PhpTypedReads.row(stored, [write.postType]) : PhpTypedReads.known(stored, [write.postType])) : null;
		if (found == null) {
			return WrongParent;
		}
		var above = parent == write.postId;
		for (ancestor in Native.get_post_ancestors(parent)) {
			above = above || PhpTypedReads.scalar(ancestor) == Std.string(write.postId);
		}
		return above ? WrongParent : null;
	}

	override public function fill(post:NativeAssocArray<QueryArg>):NativeAssocArray<QueryArg> {
		post["post_parent"] = Native.intArg(parent);
		return post;
	}

	override public function held(post:PostRow):Bool {
		return PhpTypedReads.scalar(PhpPosts.field(post.fields, "post_parent")) == Std.string(parent);
	}
}
#end
