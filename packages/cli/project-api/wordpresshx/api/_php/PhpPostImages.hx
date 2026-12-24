package wordpresshx.api._php;

#if php
import php.NativeIndexedArray;
import wordpresshx.api.PostImage;
import wordpresshx.api._php.Native;

/* The featured images of posts, for `with: [FeaturedImage(size)]`. (No doc comment here, which Haxe would copy into the PHP.) */
@:allow(wordpresshx.api._internal.PostParts)
@:access(wordpresshx.api._php.PhpRenderedContent)
final class PhpPostImages {
	/* Reads the images of the posts, with their meta, into WordPress's cache with two queries. */
	static function load(postIds:Array<Int>):Void {
		final images = new NativeIndexedArray<Int>();
		for (postId in postIds) {
			final id = PhpPosts.whole(Native.get_post_thumbnail_id(postId));
			if (id > 0) {
				images.push(id);
			}
		}
		Native._prime_post_caches(images, false, true);
	}

	static function read(postId:Int, size:String):Null<PostImage> {
		final id = PhpPosts.whole(Native.get_post_thumbnail_id(postId));
		final found = id < 1 ? null : Native.wp_get_attachment_image_src(id, size);
		if (found == null || !Native.is_array(found)) {
			return null;
		}
		// The URL, the width and the height.
		final source = Native.arrayEntries(found);
		final html = PhpPosts.text(Native.get_the_post_thumbnail(postId, size));
		PhpRenderedContent.texts[html] = true;
		return {
			id: id,
			url: PhpPosts.text(PhpPosts.field(source, "0")),
			// As `wp_get_attachment_image` reads it.
			alt: StringTools.trim(Native.strip_tags(PhpPosts.text(Native.get_metadata_raw("post", id, "_wp_attachment_image_alt", true)))),
			width: PhpPosts.whole(PhpPosts.field(source, "1")),
			height: PhpPosts.whole(PhpPosts.field(source, "2")),
			html: Native.renderedContent(html)
		};
	}
}
#end
