package wordpresshx.api._php;

#if php
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpPostField;

/**
	`featuredImage`: an image of the media library that the user may read, or 0
	for none, on a post type with thumbnails. It is post meta, so setting it is
	no save, as for the terms.
**/
@:access(wordpresshx.api._php.PhpTypedReads)
final class PhpImageField extends PhpPostField {
	final image:Int;

	public function new(image:Int) {
		this.image = image;
	}

	override public function saved():Bool {
		return false;
	}

	override public function wrong(write:PostWrite):Null<PostRefusal> {
		return Native.post_type_supports(write.postType, "thumbnail")
			&& (image == 0 || (image > 0 && usable(write.checked))) ? null : WrongImage;
	}

	/** `set_post_thumbnail` takes the featured image away when the new one has no picture, such as a PDF, so that is asked first. */
	function usable(checked:Bool):Bool {
		final post = Std.downcast(Native.get_post(image), WpPost);
		if (post == null) {
			return false;
		}
		final fields = Native.get_object_vars(post);
		return PhpPosts.text(PhpPosts.field(fields, "post_type")) == "attachment"
			&& PhpPosts.text(PhpPosts.field(fields, "post_status")) != "trash"
			&& (!checked || Native.current_user_can("read_post", image))
			&& PhpPosts.text(Native.wp_get_attachment_image(image, "thumbnail")) != "";
	}

	override public function store(postId:Int):Bool {
		if (image == 0) {
			Native.delete_post_thumbnail(postId);
		} else {
			Native.set_post_thumbnail(postId, image);
		}
		return PhpTypedReads.number(postId, "_thumbnail_id", 0) == image;
	}
}
#end
