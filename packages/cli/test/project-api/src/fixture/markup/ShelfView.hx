package fixture.markup;

import fixture.blocks.BannerSettings;
import fixture.blocks.Shelf;
import fixture.blocks.ShelfContext;
import fixture.blocks.ShelfLink;
import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.Post;

/** Sharing a class with the context must never turn the loader's settings input into a context input. */
final class ShelfView {
	public static function render(shelf:Shelf, context:BannerSettings, posts:Array<Post>, settings:BannerSettings):ServerMarkup {
		return <ul class="shelf"><for {post in posts}><li>{post.title}</li></for></ul>;
	}

	/** The post shelf's render function: the attributes record, its context, its inner content, the loader's posts, then the settings. */
	public static function inContext(shelf:Shelf, context:ShelfContext, content:BlockContent, posts:Array<ShelfLink>, settings:BannerSettings):ServerMarkup {
		return
			<section class="post-shelf" data-post-type={context.postType}>{content}<ul><for {post in posts}><li><a href={post.link}>{post.title}</a></li></for></ul></section>;
	}
}
