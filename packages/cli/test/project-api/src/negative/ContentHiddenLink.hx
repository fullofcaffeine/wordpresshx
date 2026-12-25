package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** The link of a post without a page, read from a list with the author's name; that of a post of core is fine. */
final class ContentHiddenLink {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true})]
	});

	public static function links():Array<String> {
		final links = [for (post in Posts.list(Post, {perPage: 3})) post.link];
		for (task in Posts.list(Task, {status: Pending, with: [Author]})) {
			links.push(task.author.name + task.link);
		}
		return links;
	}
}
