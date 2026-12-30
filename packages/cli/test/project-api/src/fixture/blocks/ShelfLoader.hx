package fixture.blocks;

import wordpresshx.api.Post;
import wordpresshx.api.Posts;

/** The shelf block's loader: private-runtime code that reads WordPress, with the attributes and a settings class. */
final class ShelfLoader {
	public static function newest(shelf:Shelf, settings:BannerSettings):Array<Post> {
		return Posts.list(Post, {perPage: shelf.size});
	}

	/** A post's link goes into the record as it is. */
	public static function linked(shelf:Shelf, context:ShelfContext, settings:BannerSettings):Array<ShelfLink> {
		return [for (post in newest(shelf, settings)) {title: post.title, link: post.link}];
	}
}
