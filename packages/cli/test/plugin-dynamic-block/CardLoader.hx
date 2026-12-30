package typed.cards;

import wordpresshx.api.Post;
import wordpresshx.api.Posts;

/** The Query Loop uses "Listed" to ask for the title of this item's post. */
final class CardLoader {
	public static function load(card:Card, where:CardContext):{final title:String;} {
		if (card.title == "Listed" && where.postType == "post") {
			final post = Posts.find(Post, where.postId);
			if (post != null) {
				return {title: post.title};
			}
		}
		return {title: card.title};
	}
}
