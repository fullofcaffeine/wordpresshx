package wordpresshx.api._php;

#if php
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.MoreFields;
import wordpresshx.api._php.PhpPostField;

using Lambda;

/** Puts the fields of a write that `PostValues` does not name into one `MoreFields`. */
final class PhpPostFields {
	/** The fields that are not null, as one. */
	public static function of(given:Array<Null<PhpPostField>>):MoreFields {
		final fields:Array<PhpPostField> = [for (field in given) if (field != null) field];
		return {
			saved: fields.exists(field -> field.saved()),
			dates: fields.exists(field -> field.dates()),
			refusal: write -> refusal(fields, write),
			fill: post -> fields.fold((field, filled) -> field.fill(filled), post),
			// Only the featured image is stored after the post.
			store: postId -> fields.foreach(field -> field.store(postId)) ? null : "wordpresshx_image",
			held: post -> fields.foreach(field -> field.held(post))
		};
	}

	static function refusal(fields:Array<PhpPostField>, write:PostWrite):Null<PostRefusal> {
		if (write.checked && fields.exists(field -> !field.allowed(write))) {
			return NotAllowed;
		}
		for (field in fields) {
			final reason = field.wrong(write);
			if (reason != null) {
				return reason;
			}
		}
		return null;
	}
}
#end
