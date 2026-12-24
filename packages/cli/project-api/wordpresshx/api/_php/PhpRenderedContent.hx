package wordpresshx.api._php;

#if php
import php.Global;
import php.NativeAssocArray;

/**
	The rendered content that markup may print as WordPress prints it.

	`RenderedContent` is an abstract over `String`, and Haxe code can make
	one of any text with an unchecked conversion, an extern or a cache. So the proof is not the
	type: it is this list of the texts that `Posts.renderedContent` got from
	the `the_content` filters in this request. The generated adapter asks
	`isOwnPage` for each value that a loader returns, and filters the others.

	Only the content of a post type whose posts have pages of their own
	(`is_post_type_viewable`) is in the list. The site then shows the same
	HTML at the post's own address, so printing it adds no way to run a script.
	Posts without a page, such as messages that visitors send, stay filtered.

	The `<img>` of a featured image is in the list too (`PhpPostImages`): WordPress
	made it from the media library, and every theme prints it as it is.
	`wp_kses_post` would take out its `srcset` and `sizes`.
**/
@:allow(wordpresshx.api._php.PhpPostContent)
final class PhpRenderedContent {
	/** Each text as a key. PHP does not copy the text for it. */
	static final texts:NativeAssocArray<Bool> = new NativeAssocArray();

	/** `html` is what the `the_content` filters gave for a post of the type `postType`. */
	static function add(html:String, postType:String):Void {
		if (Native.is_post_type_viewable(postType)) {
			texts[html] = true;
		}
	}

	/** Whether `html` is, byte for byte, the content of a post as its own page shows it, or its featured image. */
	public static function isOwnPage(html:String):Bool {
		return Global.isset(texts[html]);
	}
}
#end
