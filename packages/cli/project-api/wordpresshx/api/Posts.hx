package wordpresshx.api;

#if macro
import haxe.macro.Expr;
#end

/**
	Read posts from WordPress, and create, change and delete them.

	`find` and `list` take the post type they read: a post type class that
	`postTypes` of `WordPress.plugin` declares, such as `Task`, or `Post` or
	`Page`. For a post type class they return `PostOf<Task>`, with the post
	meta read into an instance of the class.

	`storedContent` and `renderedContent` read the content of one post, which
	no other read returns.

	Only published posts reach every visitor, and none of a post type with
	`hiddenFromVisitors`: a published post of such a type is only for its
	author and for who may edit it. A post with another status is
	returned only when the current user may read it, by WordPress's
	`read_post` capability check, as the core REST posts endpoint decides for
	one post. So a public route cannot show a draft or a private post to a
	visitor. (For a list, core REST refuses a non-published status to a user
	without `edit_posts`; `list` returns such a user the posts
	they may read, which for a visitor is none.) In a cron job or a WP-CLI command the
	current user is usually nobody (user 0), so there only published posts
	are returned; `findWithoutPermissionCheck` and
	`listWithoutPermissionCheck` are for that code. A password-protected
	post returns its title and slug, as core REST does.

	`find` and `list` return only the post type they name, and only the
	statuses in `PostStatus`. Attachments, revisions, menu items, reusable blocks,
	templates, other plugins' post types, and trashed or auto-draft posts
	never are.

	Hook callbacks, route handlers, settings sanitizers and loaders can call
	these functions; stock Haxe compiles them to PHP. Code in the markup
	package cannot call them, which is a compile error there: a dynamic
	block's render function or a settings intro gets posts from a loader
	(`load:`), as a parameter.
**/
final class Posts {
	/** The most posts that one page of a list holds, as for WordPress's REST `per_page`. */
	public static inline final MAX_PER_PAGE = 100;

	/**
		The post of one post type with this id, slug or post meta value:

		```haxe
		final task = Posts.find(Task, id); // Null<PostOf<Task>>
		if (task != null && !task.meta.done) { ... }

		Posts.find(Page, {slug: "about"});
		Posts.find(Item, {meta: {number: "A-17"}});
		```

		The post type is a post type class that `postTypes` of
		`WordPress.plugin` declares, or `Post` or `Page`, which give a `Post`.
		It is null when there is no such post, when it has another post type,
		when its status is not in `PostStatus`, when its status is not
		`Publish` and the current user may not read it (`read_post`), when it
		is a published post of a type with `hiddenFromVisitors` that the user
		neither wrote nor may edit, or when `id` is not positive.

		By `slug` or by one field of `meta`, it is the oldest such post that
		the user may read, whatever its status, not only a published one.
		The value is looked up in the form in which WordPress stores it, after
		the field's `sanitize` method. A null or empty value finds nothing,
		and so does the field's default, which every post without a
		value reads. Pages below different parents can have the same slug.

		The meta of a post that the user
		may read is returned; it is in the post type's REST API too.

		Each meta value is the stored one, read with `get_metadata_raw`, so a
		post with none reads the field's default, as does a value of another
		type, such as one that other code stored before the plugin was
		active. When a key has several stored rows, the first one is read.

		`with` adds what costs more than the post itself, only to this read
		(`PostPart`): `Posts.find(Task, id, {with: [Author]})` gives a
		`PostOf<Task> & WithAuthor`, whose `author` has the name.

		While the post type is not registered, such as in a callback of
		`plugins_loaded` or `after_setup_theme`, which run before `init`
		registers the plugin's post types, it is null.
	**/
	public static macro function find(?postType:Expr, ?key:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.find(postType, key, options, true);
	}

	/**
		`find` without asking whether the current user may read the post: for
		code that runs without a user, such as an import in a cron job, which
		must find its own drafts again:

		```haxe
		final known = Posts.findWithoutPermissionCheck(Item, {meta: {number: row.number}});
		final stored = if (known == null) {
			Posts.createWithoutPermissionCheck(Item, {title: row.title, meta: {number: row.number}}).match(Created(_));
		} else {
			Posts.updateWithoutPermissionCheck(known, {title: row.title}).match(Updated(_));
		};
		```

		It returns a draft, a pending, a scheduled and a private post to
		anyone, so never show or answer what it returns to a visitor: use
		`find` for that. Everyone who may edit a post may also write a meta
		field without an `auth`, so give the field that an import finds its
		posts by one, such as `ManageOptions`: a contributor could otherwise
		give a post of theirs the number of another, and the import would
		change that one. It finds no post in the trash. By `slug` or `meta`,
		it also ignores the SQL filters with which another plugin hides posts
		from the current user or language.
	**/
	public static macro function findWithoutPermissionCheck(?postType:Expr, ?key:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.find(postType, key, options, false);
	}

	/**
		The posts of one post type, or one page of them:

		```haxe
		final tasks = Posts.list(Task, {
			status: Publish,                         // the default; or several: [Draft, Pending]
			perPage: 20, page: 2,                     // 10 and 1 by default
			orderBy: Title, order: Asc,               // Date and Desc by default
			search: query.search,                     // null: no search
			author: userId, parent: 0,                // by the ID of the author, and of the post above
			exclude: [task.id],                       // not this one
			term: {taxonomy: Topic, slug: query.topic}, // a null slug: no topic filter
			meta: {done: query.done},                 // one post meta field; null: no meta filter
			with: [Author, FeaturedImage(Medium)]     // task.author, task.featuredImage
		});
		```

		The `length` of the result is the number of posts on this page, at
		most `perPage`. `listAll` gives all of them. `listWithTotal` takes the same options and also gives
		the number of all the posts that match, for page links.

		`ids` reads the posts that you name, in your order, all of them unless the
		call has a `perPage` or a `page`: `Posts.list(Task, {ids: [7, 3]})`. An empty list
		gives no posts.

		The post type is a post type class or `Post` or `Page`, as for
		`find`; the result is an `Array<PostOf<Task>>`, or an
		`Array<Post>`. Every option is optional (`PostListOptions` lists
		the common ones), and a null value is the same as leaving it out.
		`author`, `parent`, `ids` and `exclude` take a value that is never null, because a null
		one would list the posts of everybody.
		`with` adds the author's name, the rendered excerpt or the featured
		image to each post (`PostPart`). The authors cost two queries for the
		whole list, and so do the images; the excerpts cost none of their own,
		but WordPress renders the content of each post without one.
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
		the `posts_*` SQL filters, such as a multilingual plugin's. The posts that the current
		user may not read, those of
		another type and those with another status are left out afterwards,
		as for `find`, so a page can have fewer posts than `perPage` and not be
		the last one. Of a status other than
		`Publish`, the database finds only the
		posts the user may read. For several statuses this needs the SQL
		filters: when a `pre_get_posts` action suppresses them, the list is
		empty and its total 0.

		Before `init`, and for a visitor's list of another status than
		`Publish`, the result is empty without a query; the CLI README says
		why.
	**/
	public static macro function list(?postType:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.list(postType, options, true);
	}

	/**
		Every post of one post type that `list` would give on all its pages together:

		```haxe
		final children = Posts.listAll(Page, {parent: page.id, orderBy: MenuOrder, order: Asc});
		```

		It takes the options of `list` without `perPage` and `page`, and asks
		the same permission. It runs one query, so no post is missed or
		doubled when somebody saves one meanwhile.

		There is no upper limit: the memory of the request must hold every post
		with its content. A `pre_get_posts` action that sets a page size does
		not cut the list; one that turns off `nopaging` does. So use it
		for lists whose size you know, such as pages, children or the choices of a
		field, and `list` with a `page` for posts that keep coming.
	**/
	public static macro function listAll(?postType:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.list(postType, options, true, false, true);
	}

	/**
		`list`, with how many posts match on all the pages together:

		```haxe
		final found = Posts.listWithTotal(Task, {perPage: 20, page: query.page});
		found.posts; found.total; found.pages;
		```

		To count them, the database goes through every post that matches, and
		WordPress runs one more query, or two for a page past the last. So use
		`list` when the code shows no total and no page links. A post that `list` leaves out
		still counts in `total`. A page past the last has no posts and the
		total of all of them, as the core REST API counts it. `pages` divides
		`total` by the page size WordPress used, which a `pre_get_posts`
		action can change.
	**/
	public static macro function listWithTotal(?postType:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.list(postType, options, true, true);
	}

	/**
		`list` without asking whether the current user may read the posts, as
		`findWithoutPermissionCheck`: for a cron job that publishes, trashes
		or deletes posts that are not public.

		```haxe
		for (item in Posts.listWithoutPermissionCheck(Item, {status: Draft, perPage: 100})) { ... }
		```

		`status` must be written here, so that nobody gets drafts by leaving
		something out; a value that is null when the code runs reads
		`Publish`. The other options are those of `list`. A post of another
		status is left out, whatever another plugin did to the query. A status is no owner: `Draft` gives everybody's
		drafts, also the unfinished text of a contributor. The SQL
		filters of other plugins do not run. The newest posts
		come first; `order: Asc` gives the oldest. WordPress moves the date of
		a draft without one of its own at each save. When the loop changes the
		status or deletes the posts, read page 1 again instead of page 2.
	**/
	public static macro function listWithoutPermissionCheck(?postType:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.list(postType, options, false);
	}

	/**
		`listAll` without asking whether the current user may read the posts,
		as `listWithoutPermissionCheck`, for a cron job that looks at every
		draft. `status` must be written here too. A loop can change or
		delete the posts, because the list was read before it starts.
	**/
	public static macro function listAllWithoutPermissionCheck(?postType:Expr, ?options:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.list(postType, options, false, false, true);
	}

	/**
		The edit link for a post that the current user may edit. Pass a `Post`
		or `PostOf<T>` from a read. A missing post, a changed post type or a
		refused edit gives `""`.

		Like `post.link`, this is a raw string that a WordPress filter can
		change. Give it to a `ValidatedUrl` field of a loader result, so the
		generated adapter checks it before markup uses it in `href`.
	**/
	public static macro function editUrl(?post:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.editUrl(post);
	}

	/**
		The content of a post as it is stored, with its block comments: what
		the editor edits, and core REST's `content.raw`. To change a part of
		a post, read it, change it and write it back:

		```haxe
		final text = Posts.storedContent(task); // Null<String>
		if (text != null) {
			switch Posts.update(task, {content: text + "<!-- wp:paragraph --><p>Done.</p><!-- /wp:paragraph -->"}) { ... }
		}
		```

		It is null when the current user may not edit the post (`edit_post`),
		also when they may read it: the text can hold what the page does not
		show. It is null too when the post is gone or in the trash.

		Test for null, as above: `null + "more"` is the text "nullmore". Code
		without a user, such as a cron job, always gets null here, so there
		use `storedContentWithoutPermissionCheck` together with
		`updateWithoutPermissionCheck`.

		To show a post, use `renderedContent`: server HXX would print this
		text escaped, comments and tags included.
	**/
	public static macro function storedContent(?post:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.content("storedContent", post, true);
	}

	/**
		`storedContent` without asking whether the current user may edit the
		post: for a cron job that changes the content. It gives the text of a
		private and of a password-protected post too, so never show or answer
		it to a visitor.

		Write the text back with `updateWithoutPermissionCheck`, and only when
		it is not null: in Haxe, `null + "more"` is the text "nullmore", which
		would replace the content.
	**/
	public static macro function storedContentWithoutPermissionCheck(?post:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.content("storedContent", post, false);
	}

	/**
		The content of a post as a page shows it, with its blocks and
		shortcodes rendered by the `the_content` filters: core REST's
		`content.rendered`.

		```haxe
		// a loader; markup prints `{recipe.content}` as HTML
		final content = Posts.renderedContent(recipe); // Null<RenderedContent>
		```

		It is null when the current user may not read the post, when the post
		has a password that the visitor has not given, and when the post is
		gone or in the trash. Where a block in the content of a post shows the
		content of other posts, those are rendered too, but a block in one of
		them gets null for every post, and a post gets null inside itself:
		posts that show each other would otherwise never end.

		In a loader's record, write
		`Posts.renderedContent(recipe) ?? Posts.noContent()`, or leave such a
		post out of the list. Without one of them the record is a compile error.

		Rendering runs every block of the post, so do it for the posts that
		you show, not for each post of a long list.
	**/
	public static macro function renderedContent(?post:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.content("renderedContent", post, true);
	}

	/** Content that prints nothing, for a record that shows a post without its content. */
	public static function noContent():RenderedContent {
		#if php
		return wordpresshx.api._php.Native.renderedContent("");
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		Create a post:

		```haxe
		switch Posts.create(Task, {
			title: form.title,
			content: form.notes,                             // blocks or HTML
			status: Publish,                                 // Draft when left out
			featuredImage: form.image,                       // the ID of an image in the media library
			terms: {taxonomy: Topic, slugs: [form.topic]},
			meta: {due: form.due}
		}) {
			case Created(task): // task.id, task.link
			case Refused(_): // the user may not; nothing was created
			case Failed(task, failure): // not everything is stored; task is null when there is no post
		}
		```

		The post type is a post type class that `postTypes` declares, or
		`Post` or `Page`, as for `find`. The fields are those of `update`, and
		each may be left out, but WordPress creates no `Post` without a title,
		content and excerpt (`Refused(EmptyPost)`). The current user is the
		author when `author` is left out. The result must be used
		(`PostCreate`).

		**The current user must be allowed to**, by the capabilities of the
		post type: to create posts of it (`create_posts`, for the plugin's
		types that is `edit_posts`), to publish them for the status `Publish`,
		`Private` or `Future`, or with a `date` (`publish_posts`), and to assign each term and write each
		meta field, as for `update`.
	**/
	public static macro function create(?postType:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.create(postType, fields, true);
	}

	/**
		`create` without asking whether the current user may, as
		`updateWithoutPermissionCheck`: for an import in a cron job, or a post
		that a visitor's message becomes. Declare the type of such posts with
		`hiddenFromVisitors: true`, so that no visitor can read them. Without
		a user the post has no author.

		**The text can come from a visitor, and nothing else.** WordPress
		filters `title` and `content` for the current user, so a visitor
		stores no script, and a meta field has its `sanitize` method, or is
		text that must be escaped where it is printed. Shortcodes and blocks
		stay in `content` and run when it is shown, so let somebody read a
		visitor's content before a page shows it. The
		filter follows the user of the request: in an administrator's request
		WordPress keeps the scripts of a visitor's text. A visitor must never
		choose anything else, such as the status, the author, the date, the
		terms, the featured image, or which post is changed.

		`find` and `list` give code without a user only published posts. An
		import that runs again finds the drafts that it created with
		`findWithoutPermissionCheck`.
	**/
	public static macro function createWithoutPermissionCheck(?postType:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.create(postType, fields, false);
	}

	/**
		Change a post:

		```haxe
		switch Posts.update(task, {status: Publish, meta: {due: form.due, done: false}}) {
			case Updated(saved): // saved.meta.due: the date as it is stored
			case Refused(_): // the user may not; nothing was changed
			case Failed(failure): // WordPress did not store all of it; failure.code says what stopped it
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
		- `excerpt`, as text;
		- `status`: `Draft`, `Pending`, `Private`, `Publish` or, with a `date`,
		  `Future`;
		- `date`: a `PostDate`, such as `PostDate.site("2027-01-05T09:00")`.
		  WordPress publishes a `Future` post when its date comes. The status
		  and the date must agree (`DatePassed`, `DateAhead`), and a draft keeps the date;
		- `author`: the ID of a user who may edit posts of this type;
		- `parent`: the ID of a post of the same hierarchical type, or 0 for
		  none;
		- `featuredImage`: the ID of an image in the media library, or 0 for
		  none;
		- `terms`: `{taxonomy: Topic, slugs: ["news"]}`, or a list of them for
		  several taxonomies of the post type. `Category` and `Tag` are the
		  taxonomies of WordPress's posts. The terms replace those that
		  the post has in the taxonomy, and `[]` removes them all. A slug
		  without a term is refused: no term is created;
		- `meta`: the fields of the post type class, each with a value of its
		  type. WordPress runs a field's `sanitize` method on it. A `Post` has
		  none.

		**The current user must be allowed to**: to edit the post
		(`edit_post`), to publish it when the status becomes `Publish`,
		`Private` or `Future`, or a `date` is given (`publish_post`), to edit
		the posts of others for another `author` than themselves
		(`edit_others_posts`), to assign each term (`assign_terms` of
		the taxonomy), and to write each meta field (`edit_post_meta`, which
		asks for the capability that the post type's `auth` gives the field),
		as for the core REST API. All of it is asked before the first write.
		A visitor, and code without a user, such as a cron job, is always
		refused: `updateWithoutPermissionCheck` is for those.

		A title, content, excerpt, slug, status, date, author or parent is a save, as in the editor: it adds
		a revision where the post type has them, and runs the save actions
		once, after the terms and meta. A callback of `PostTypes.afterSave` or
		`saved` may call `update`: a callback does not run again for a save
		that it makes itself. Terms, meta and a featured image alone are no save.
	**/
	public static macro function update(?post:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.update(post, fields, true);
	}

	/**
		`update` without asking whether the current user may write: for code
		that runs without a user, such as a cron job, or that changes a value
		on the plugin's own behalf, such as a counter that every visitor
		raises. The caller decides who may cause the write. A visitor's text
		can become the title, the content or a meta field, as for
		`createWithoutPermissionCheck`. A visitor must never choose which post
		it is, or any other field.

		`Refused(reason)` here says that the post is gone, in the trash or of
		another type (`NoSuchPost`), that its post type is not registered
		(`NotRegistered`), or that a value given cannot be used, such as a
		term that does not exist (`NoSuchTerm`): see `PostRefusal`.

		WordPress still filters HTML as for the current user. A save of the
		title alone also passes the stored content through that filter, so
		without a user it removes markup, such as an `iframe`, that an
		administrator wrote there.
	**/
	public static macro function updateWithoutPermissionCheck(?post:Expr, ?fields:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.update(post, fields, false);
	}

	/**
		Move a post to the trash, from which a user or `restore` can bring it back:

		```haxe
		switch Posts.trash(form.task) {
			case Removed: // it is in the trash
			case Refused(_): // the user may not, or this site has no trash; nothing was changed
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
		Move a post back from the trash:

		```haxe
		switch Posts.restore(Task, id) {
			case Updated(task): // a draft again, with its terms, meta and comments
			case Refused(_): // the user may not, or it is not in the trash
			case Failed(_): // WordPress kept it there
		}
		```

		It takes the post type and the ID, because no read returns a post that
		is in the trash. WordPress makes it a `Draft`, whatever it was before,
		and `task.status` tells it when another plugin chose another status.
		As in WordPress's admin screens, the current user must be allowed to
		delete the post (`delete_post`). It is a save, as `trash` is.
	**/
	public static macro function restore(?postType:Expr, ?id:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.restore(postType, id, true);
	}

	/** `restore` without asking whether the current user may, as `updateWithoutPermissionCheck`. */
	public static macro function restoreWithoutPermissionCheck(?postType:Expr, ?id:Expr):Expr {
		return wordpresshx._internal.TypedWriteMacros.restore(postType, id, false);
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

	/* The reads before `find` and `list`: a call is a compile error that shows the new form. */
	@:noCompletion
	public static macro function get(arguments:Array<Expr>):Expr {
		return wordpresshx._internal.TypedReadMacros.removedGet(arguments);
	}

	@:noCompletion
	public static macro function query(arguments:Array<Expr>):Expr {
		return wordpresshx._internal.TypedReadMacros.removedQuery(arguments);
	}
}
