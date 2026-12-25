package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.HookPost;
import wordpresshx.api.PostStatus;
import wordpresshx.api._php.Native;

/*
	(Not a doc comment, which Haxe would copy into every plugin that uses it.)

	The `HookPost` of the `WP_Post` that a hook passed. The generated hook
	adapter calls it, after its check that the `ID`, as an int, is from 1 to
	2147483647.
 */
final class PhpHookPosts {
	public static function passed(post:WpPost):HookPost {
		final fields = Native.get_object_vars(post);
		final texts = stored(fields);
		final status = PhpPosts.field(fields, "post_status");
		// Like a draft, the empty post of Add New has zeros for its date and is given one when it is published.
		final dated = PhpPosts.text(status) == "auto-draft" ? PostStatus.Draft : PhpPosts.postStatus(status) ?? PostStatus.Publish;
		return {
			id: Native.intval(fields["ID"]),
			typeName: PhpPosts.text(PhpPosts.field(fields, "post_type")),
			statusName: PhpPosts.text(status),
			title: PhpPosts.text(PhpPosts.field(texts, "post_title")),
			slug: PhpPosts.text(PhpPosts.field(texts, "post_name")),
			content: PhpPosts.text(PhpPosts.field(texts, "post_content")),
			excerpt: PhpPosts.text(PhpPosts.field(texts, "post_excerpt")),
			date: PhpPosts.date(dated, fields),
			modified: PhpPosts.modified(fields),
			authorId: PhpPosts.whole(PhpPosts.field(fields, "post_author")),
			parentId: PhpPosts.whole(PhpPosts.field(fields, "post_parent")),
			menuOrder: PhpPosts.whole(PhpPosts.field(fields, "menu_order"))
		};
	}

	/*
		The columns with the raw texts. WordPress escapes the texts of a post
		that it shows in a form and notes it in the property `filter`, such as
		`edit` on the classic edit screen. The escape cannot be undone, so
		their texts are then those of the stored post; a post that is gone
		keeps what the hook passed. `sample` marks a post with a proposed slug
		and raw texts.
	 */
	static function stored(fields:NativeAssocArray<NativeValue>):NativeAssocArray<NativeValue> {
		return switch PhpPosts.text(PhpPosts.field(fields, "filter")) {
			case "" | "raw" | "sample": fields;
			case _:
				final post = Std.downcast(Native.get_post(Native.intval(fields["ID"])), WpPost);
				post == null ? fields : Native.get_object_vars(post);
		};
	}

	/* As `PhpPosts.record`: before `setup_theme` WordPress cannot make the URL of a page. */
	public static function link(id:Int):String {
		return Native.did_action("setup_theme") > 0 ? PhpPosts.link(id) : "";
	}
}
#end
