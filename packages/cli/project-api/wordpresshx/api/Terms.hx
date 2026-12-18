package wordpresshx.api;

#if macro
import haxe.macro.Expr;
#end

/** Read the terms of the plugin's taxonomies. */
final class Terms {
	/**
		The terms of a taxonomy that a post has:

		```haxe
		final task = Posts.find(Task, id);
		final topics = Terms.forPost(Topic, task); // Null<Array<Term>>
		```

		The taxonomy is a taxonomy class that `taxonomies` of
		`WordPress.plugin` declares, attached to the post's post type. The
		post is one that `Posts.find` or `Posts.list` returned, a
		`PostOf<Task>`, or a `Post` for core's posts and pages; it is read
		again, with the checks of `Posts.find`.

		It is `[]` for a post without terms of the taxonomy, and null when
		the post is null or no longer one that `Posts.find` returns, or when
		WordPress answers an error, such as for a taxonomy that is not
		registered yet: a hook that runs before `init` registers the
		taxonomies. The terms are in WordPress's order, by name, and come
		from its term cache, which `Posts.list` fills for every post it
		reads.
	**/
	public static macro function forPost(?taxonomy:Expr, ?post:Expr):Expr {
		return wordpresshx._internal.TypedReadMacros.termsForPost(taxonomy, post);
	}
}
