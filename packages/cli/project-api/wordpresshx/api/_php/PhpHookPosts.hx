package wordpresshx.api._php;

#if php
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
		final status = PhpPosts.field(fields, "post_status");
		// Like a draft, the empty post of Add New has zeros for its date and is given one when it is published.
		final dated = PhpPosts.text(status) == "auto-draft" ? PostStatus.Draft : PhpPosts.postStatus(status) ?? PostStatus.Publish;
		return {
			id: Native.intval(fields["ID"]),
			typeName: PhpPosts.text(PhpPosts.field(fields, "post_type")),
			statusName: PhpPosts.text(status),
			title: PhpPosts.text(PhpPosts.field(fields, "post_title")),
			slug: PhpPosts.text(PhpPosts.field(fields, "post_name")),
			content: PhpPosts.text(PhpPosts.field(fields, "post_content")),
			excerpt: PhpPosts.text(PhpPosts.field(fields, "post_excerpt")),
			date: PhpPosts.date(dated, fields),
			modified: PhpPosts.modified(fields),
			authorId: PhpPosts.whole(PhpPosts.field(fields, "post_author")),
			parentId: PhpPosts.whole(PhpPosts.field(fields, "post_parent")),
			menuOrder: PhpPosts.whole(PhpPosts.field(fields, "menu_order"))
		};
	}

	/* As `PhpPosts.record`: before `setup_theme` WordPress cannot make the URL of a page. */
	public static function link(id:Int):String {
		return Native.did_action("setup_theme") > 0 ? PhpPosts.link(id) : "";
	}
}
#end
