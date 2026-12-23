package wordpresshx.api;

#if macro
import haxe.macro.Expr;
#end

/**
	Read posts from WordPress, and create, change and delete them.

	`find` and `list` take the post type they read: a post type class that
	`postTypes` of `WordPress.plugin` declares, such as `Task`, or `Post` or
	`Page`. For a post type class they return `PostOf<Task>`, with the post
	meta read into an instance of the class. `get` and `query` are the older
	reads of blog posts and pages, whose post type is a value (`PostType`),
	not a class.

	Only published posts reach every visitor. A post with another status is
	returned only when the current user may read it, by WordPress's
	`read_post` capability check, as the core REST posts endpoint decides for
	one post. So a public route cannot show a draft or a private post to a
	visitor. (For a list, core REST refuses a non-published status to a user
	without `edit_posts`; `query` and `list` return such a user the posts
	they may read, which for a visitor is none.) In a cron job or a WP-CLI command the
	current user is usually nobody (user 0), so there only published posts
	are returned. A password-protected post returns its title and slug, as
	core REST does.

	`get` and `query` return only the post types in `PostType`, `find` and
	`list` only the post type they name, and all of them only the statuses in
	`PostStatus`. Attachments, revisions, menu items, reusable blocks,
	templates, other plugins' post types, and trashed or auto-draft posts
	never are.

	Hook callbacks, route handlers, settings sanitizers and loaders can call
	these functions; stock Haxe compiles them to PHP. Code in the markup
	package cannot call them, which is a compile error there: a dynamic
	block's render function or a settings intro gets posts from a loader
	(`load:`), as a parameter.
**/
final class Posts {
	/** The most posts one query returns, as for WordPress's REST `per_page`. */
	public static inline final MAX_LIMIT = 100;

	/** The number of posts a query returns when it does not set `limit`. */
	public static inline final DEFAULT_LIMIT = 10;

	/**
		The newest posts of one type and status, newest first, at most
		`limit` of them. Every field of `query` is optional: `Posts.query()`
		reads the 10 newest published blog posts.

		For a status other than `Publish`, WordPress returns only posts that
		the current user may read (WP_Query's `perm`), so `limit` counts
		those. A filter can still remove posts afterwards, so the result can
		be shorter than `limit`.

		On PHP this is WordPress's `get_posts` with its documented defaults:
		sticky posts are not moved to the front, and the `posts_*` SQL filters
		do not run. Plugins that add a language or another condition through
		those filters, such as multilingual plugins, therefore do not narrow
		the result. The `pre_get_posts` action and the `posts_pre_query`
		filter still run.
	**/
	public static function query(?query:PostQuery):Array<Post> {
		final type = query == null || query.type == null ? PostType.Post : query.type;
		final status = query == null || query.status == null ? PostStatus.Publish : query.status;
		final requested = query == null || query.limit == null ? DEFAULT_LIMIT : query.limit;
		final limit = requested < 1 ? 1 : requested > MAX_LIMIT ? MAX_LIMIT : requested;
		#if php
		return wordpresshx.api._php.PhpPosts.query(type, status, limit);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		The post of one post type with this id:

		```haxe
		final task = Posts.find(Task, id); // Null<PostOf<Task>>
		if (task != null && !task.meta.done) { ... }
		```

		The post type is a post type class that `postTypes` of
		`WordPress.plugin` declares, or `Post` or `Page`, which give a `Post`.
		It is null when there is no such post, when it has another post type,
		when its status is not in `PostStatus`, when its status is not
		`Publish` and the current user may not read it (`read_post`), or when
		`id` is not positive, as for `get`. The meta of a post that the user
		may read is returned; it is in the post type's REST API too.

		Each meta value is the stored one, read with `get_metadata_raw`, so a
		post with none reads the field's default, as does a value of another
		type, such as one that other code stored before the plugin was
		active. When a key has several stored rows, the first one is read.

		While the post type is not registered, such as in a callback of
		`plugins_loaded` or `after_setup_theme`, which run before `init`
		registers the plugin's post types, it is null.
	**/
	public static macro function find(?postType:Expr, ?id:ExprOf<Int>):Expr {
		return wordpresshx._internal.TypedReadMacros.find(postType, id);
	}

	/**
		One page of the posts of one post type, with how many match in all:

		```haxe
		final found = Posts.list(Task, {
			status: Publish,                         // the default
			perPage: 20, page: 2,                     // 10 and 1 by default
			orderBy: Title, order: Asc,               // Date and Desc by default
			search: query.search,                     // null: no search
			term: {taxonomy: Topic, slug: query.topic}, // a null slug: no topic filter
			meta: {done: query.done}                  // one post meta field; null: no meta filter
		});
		found.posts; found.total; found.pages;
		```

		The post type is a post type class or `Post` or `Page`, as for
		`find`; the result is a `PostList<PostOf<Task>>`, or a
		`PostList<Post>`. Every option is optional (`PostListOptions` lists
		the common ones), and a null value is the same as leaving it out.
		`term` filters by one term of a taxonomy class that `taxonomies`
		declares for this post type, by its slug; WordPress includes the
		posts of its child terms. A null or empty slug (`?topic=`, an "All"
		choice) is no term filter. `meta` filters by one post meta field of
		the post type class, equal to a value of the field's type, and a null
		value is no meta filter; a post with no stored value reads as the
		default, so it matches the default.
		A stored value that other code wrote in another form reads as the
		default but does not match it, and a post with several rows for the
		key matches when any of them does.

		It runs one `WP_Query` with WordPress's filters: `pre_get_posts` and
		the `posts_*` SQL filters, such as a multilingual plugin's, which
		`query` suppresses as `get_posts` does. The posts that the current
		user may not read, those of
		another type and those with another status are left out afterwards,
		as for `find`; they still count in `total`. A status other than
		`Publish` passes WP_Query's `perm`, so the database counts only the
		posts the user may read. A page past the last has no posts and the
		total of all of them, as the core REST API counts it. `pages` divides
		`total` by the page size WordPress used, which a `pre_get_posts`
		action can change.

		Before `init`, and for a visitor's list of another status than
		`Publish`, the result is empty without a query; the CLI README says
		why.
	**/
	public static macro function list(?postType:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.list(postType, options);
	}

	/**
		Create a post:

		```haxe
		switch Posts.create(Task, {
			title: form.title,
			content: form.notes,                             // blocks or HTML
			status: Publish,                                 // Draft when left out
			terms: {taxonomy: Topic, slugs: [form.topic]},
			meta: {due: form.due}
		}) {
			case Created(task): // task.id, task.link
			case Refused: // the user may not; nothing was created
			case Failed(task): // not everything is stored; null when there is no post
		}
		```

		The post type is a post type class that `postTypes` declares, or
		`Post` or `Page`, as for `find`. The fields are those of `update`, and
		each may be left out, but WordPress creates no `Post` without a title
		and content (`Failed(null)`). The current user becomes the author. The result
		must be used (`PostCreate`).

		**The current user must be allowed to**, by the capabilities of the
		post type: to create posts of it (`create_posts`, for the plugin's
		types that is `edit_posts`), to publish them for the status `Publish`
		or `Private` (`publish_posts`), and to assign each term and write each
		meta field, as for `update`.
	**/
	public static macro function create(?postType:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.create(postType, fields, true);
	}

	/**
		`create` without asking whether the current user may, as
		`updateWithoutPermissionCheck`: for an import in a cron job, or a post
		that a visitor's message becomes. Without a user the post has no
		author, and WordPress keeps only the HTML that a visitor may write.

		`find` and `list` give code without a user only published posts, so a
		cron job does not find the drafts that it created, and creates them
		again. Give the status `Publish` to a post that it must find.
	**/
	public static macro function createWithoutPermissionCheck(?postType:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.create(postType, fields, false);
	}

	/**
		Change a post:

		```haxe
		switch Posts.update(task, {status: Publish, meta: {due: form.due, done: false}}) {
			case Updated(saved): // saved.meta.due: the date as it is stored
			case Refused: // the user may not; nothing was changed
			case Failed: // WordPress did not store it
		}
		```

		`task` is a `PostOf<Task>`, such as a form's `task` or what `find`
		returned, or a `Post`. The result must be used (`PostUpdate`). Only
		the fields given are changed, and one whose value is null stays as it
		is:

		- `title`, `content` and `slug`, as text. WordPress trims the title,
		  removes the HTML that a user without `unfiltered_html` may not
		  write, and makes the slug of a published or private post unique. An
		  empty slug asks for one made from the title. When the post is
		  `Pending` after the save and the user may not publish, WordPress
		  drops its slug, also one that it had;
		- `status`: `Draft`, `Pending`, `Private` or `Publish`. `Future` is
		  refused, because no field sets the date;
		- `terms`: `{taxonomy: Topic, slugs: ["news"]}`, or a list of them for
		  several taxonomies of the post type. The terms replace those that
		  the post has in the taxonomy, and `[]` removes them all. A slug
		  without a term is refused: no term is created;
		- `meta`: the fields of the post type class, each with a value of its
		  type. WordPress runs a field's `sanitize` method on it. A `Post` has
		  none.

		**The current user must be allowed to**: to edit the post
		(`edit_post`), to publish it when the status becomes `Publish` or
		`Private` (`publish_post`), to assign each term (`assign_terms` of
		the taxonomy), and to write each meta field (`edit_post_meta`, which
		asks for the capability that the post type's `auth` gives the field),
		as for the core REST API. All of it is asked before the first write.
		A visitor, and code without a user, such as a cron job, is always
		refused: `updateWithoutPermissionCheck` is for those.

		A title, content, slug or status is a save, as in the editor: it adds
		a revision where the post type has them, and runs the save actions
		once, after the terms and meta. A callback of `PostTypes.afterSave` or
		`saved` may call `update`: a callback does not run again for a save
		that it makes itself. Terms and meta alone are no save.
	**/
	public static macro function update(?post:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.update(post, fields, true);
	}

	/**
		`update` without asking whether the current user may write: for code
		that runs without a user, such as a cron job, or that changes a value
		on the plugin's own behalf, such as a counter that every visitor
		raises. The caller decides who may cause the write. Never use it with
		a post or a value that a request names, unless the request was
		checked.

		`Refused` here means that the post is gone, in the trash or of
		another type, that its post type is not registered, that a term does
		not exist, or that the status is `Future`.

		WordPress still filters HTML as for the current user. A save of the
		title alone also passes the stored content through that filter, so
		without a user it removes markup, such as an `iframe`, that an
		administrator wrote there.
	**/
	public static macro function updateWithoutPermissionCheck(?post:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.update(post, fields, false);
	}

	/**
		Move a post to the trash, from which a user can restore it:

		```haxe
		switch Posts.trash(form.task) {
			case Removed: // it is in the trash
			case Refused: // the user may not, or this site has no trash; nothing was changed
			case Failed: // WordPress kept it
		}
		```

		The current user must be allowed to delete the post (`delete_post`).
		Where the site has no trash (`EMPTY_TRASH_DAYS` is 0), WordPress's own
		function deletes the post for good; this one refuses. The save actions
		run, as for any change of the status, and WordPress filters the content
		of a user without `unfiltered_html` as in any save.
	**/
	public static macro function trash(?post:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.remove("trash", post, true);
	}

	/** `trash` without asking whether the current user may, as `updateWithoutPermissionCheck`. */
	public static macro function trashWithoutPermissionCheck(?post:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.remove("trash", post, false);
	}

	/**
		Delete a post for good, with its meta, comments and revisions, without
		the trash. Nothing brings it back. It answers as `trash`, and asks for
		the same `delete_post`. A post that is in the trash already is
		refused, as by every function here.
	**/
	public static macro function deletePermanently(?post:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.remove("deletePermanently", post, true);
	}

	/** `deletePermanently` without asking whether the current user may, as `updateWithoutPermissionCheck`. */
	public static macro function deletePermanentlyWithoutPermissionCheck(?post:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.remove("deletePermanently", post, false);
	}

	/**
		The post or page with this id. It is null when there is none, when
		its type is not in `PostType` or its status not in `PostStatus`, when
		its status is not `Publish` and the current user may not read it, or
		when `id` is not positive.
	**/
	public static function get(id:Int):Null<Post> {
		if (id < 1) {
			return null;
		}
		#if php
		return wordpresshx.api._php.PhpPosts.get(id);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
}
