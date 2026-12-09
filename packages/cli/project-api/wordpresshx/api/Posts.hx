package wordpresshx.api;

/**
	Read posts and pages from WordPress.

	Only published posts reach every visitor. A post with another status is
	returned only when the current user may read it, by WordPress's
	`read_post` capability check, as the core REST posts endpoint decides for
	one post. So a public route cannot show a draft or a private post to a
	visitor. (For a list, core REST refuses a non-published status to a user
	without `edit_posts`; `query` returns such a user the posts they may read,
	which for a visitor is none.) In a cron job or a WP-CLI command the
	current user is usually nobody (user 0), so there only published posts
	are returned. A password-protected post returns its title and slug, as
	core REST does.

	Only the post types in `PostType` and the statuses in `PostStatus` are
	returned. Attachments, revisions, menu items, reusable blocks, templates,
	custom post types, and trashed or auto-draft posts never are.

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
