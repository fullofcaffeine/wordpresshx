package wordpresshx.api;

#if macro
import haxe.macro.Expr;
#end

/**
	The values of a `HookPost`. Code only writes one by hand to call a
	callback in a test: `{id: 7, typeName: "post", statusName: "publish", ...}`
	is a `HookPost`.
**/
typedef HookPostValues = {
	/** The post's ID, from 1 to 2147483647. */
	final id:Int;

	/**
		The name of the post type, of any plugin, such as `"page"`,
		`"attachment"` or `"revision"`. For a post type of the plugin, ask
		`hasType(Task)`, which cannot be misspelt.
	**/
	final typeName:String;

	/** The name of the status, also one that `status` does not have, such as `"trash"`. */
	final statusName:String;

	/** The raw title, as `Posts.find` gives it: untrusted text that may hold tags and entities. */
	final title:String;

	/** The slug (`post_name`). */
	final slug:String;

	/**
		The raw content, with its block comments: the same text as
		`Posts.storedContent`, and untrusted in the same way. It is no HTML to
		print: markup escapes it, tags and comments included. To show a post,
		use `Posts.renderedContent(task)`.
	**/
	final content:String;

	/** The raw excerpt that somebody wrote; `""` for none. Untrusted text, as `title`. */
	final excerpt:String;

	/** The date, as in a post that `Posts.find` returns: a draft that nobody gave a date has none. */
	final date:PostDate;

	/** When the post was last saved. */
	final modified:PostDate;

	/** The ID of the author; 0 for a post without one. */
	final authorId:Int;

	/** The ID of the post above this one, for a revision the post that it belongs to; 0 for none. */
	final parentId:Int;

	/** The order that a page or a hierarchical post type sets in its attributes; 0 when nobody set one. */
	final menuOrder:Int;
}

/**
	The post that a WordPress hook passes to a callback, a `WP_Post` in PHP:

	```haxe
	Hook.action(CoreHooks.transitionPostStatus, Mail.onStatus)

	public static function onStatus(newStatus:String, oldStatus:String, post:HookPost):Void {
		final task = post.as(Task); // Null<PostOf<Task>>
		if (task != null && newStatus == "publish" && oldStatus != "publish") { ... }
	}
	```

	Its fields are the values of the `WP_Post` that WordPress passed, copied
	when the hook ran, and not read from the database again: after a write
	they are the old ones. A column that holds something other than text is
	`""`.

	On the classic edit screen, in hooks such as `edit_form_top`, WordPress
	passes a post whose texts it has escaped for the form. The title, slug,
	content and excerpt are then the stored ones, so they are raw here too.

	**It can be every kind of post.** A hook such as `save_post` passes the posts of
	every plugin, and drafts, revisions and posts in the trash, whoever the
	current user is. The texts may be a contributor's that nobody has
	reviewed. So before a callback shows a post to somebody, let
	`Posts.find(Task, post.id)` decide whether the current user may read it.
**/
@:forward
abstract HookPost(HookPostValues) from HookPostValues {
	/**
		The status when it is one of `PostStatus`; null for a post in the
		trash, for the empty post that WordPress makes when somebody opens
		Add New (`auto-draft`), for a revision (`inherit`) and for a status of
		another plugin. `statusName` has the name of each.
	**/
	public var status(get, never):Null<PostStatus>;

	function get_status():Null<PostStatus> {
		return switch this.statusName {
			case "publish": PostStatus.Publish;
			case "future": PostStatus.Future;
			case "draft": PostStatus.Draft;
			case "pending": PostStatus.Pending;
			case "private": PostStatus.Private;
			case _: null;
		};
	}

	/**
		This post as a post of a post type class that `postTypes` of
		`WordPress.plugin` declares, `PostOf<Task>`, or as the `Post` of
		`Post` or `Page`: what the functions of `Posts` and `Terms` take. It
		is null for a post of another type, and for one whose `status` is
		null.

		The title, the slug, the dates and the numbers are the ones that the
		hook passed. **`meta` and `link` are read from WordPress when you call
		`as`**, since a `WP_Post` has neither. While `save_post` and
		`transition_post_status` run, WordPress has often not stored the new
		meta yet, for example in every save of the block editor, and `meta`
		holds the old values. Code that needs the meta of a save belongs on
		`PostTypes.afterSave(Task)`.

		In a filter that WordPress runs while it makes the address of this
		post, such as `CoreHooks.postTypeLink`, `link` can be `""`: the
		address is not known yet. The filter's first argument has it.

		It does not ask whether the current user may read the post: the hook
		gave it to the plugin already.
	**/
	public macro function as(self:Expr, ?postType:Expr):Expr {
		return wordpresshx._internal.HookPostMacros.as(self, postType);
	}

	/**
		Whether the post is of this post type: a post type class of the
		plugin, `Post` or `Page`. Unlike `as`, it is true for a post in the
		trash too, so a callback of `CoreHooks.beforeDeletePost` can use it.
	**/
	public macro function hasType(self:Expr, ?postType:Expr):Expr {
		return wordpresshx._internal.HookPostMacros.hasType(self, postType);
	}
}
