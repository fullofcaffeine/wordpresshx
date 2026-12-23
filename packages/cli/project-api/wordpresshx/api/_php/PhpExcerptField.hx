package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api._php.Native;

/** `excerpt`: text as `content` is, which WordPress filters for a user without `unfiltered_html`. */
final class PhpExcerptField extends PhpPostField {
	final excerpt:String;

	public function new(excerpt:String) {
		this.excerpt = excerpt;
	}

	override public function fill(post:NativeAssocArray<QueryArg>):NativeAssocArray<QueryArg> {
		post["post_excerpt"] = Native.textArg(Native.wp_slash(excerpt));
		return post;
	}
}
#end
