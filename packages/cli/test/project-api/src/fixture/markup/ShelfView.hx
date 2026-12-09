package fixture.markup;

import fixture.blocks.BannerSettings;
import fixture.blocks.Shelf;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.Post;

/** The shelf block's render function: the attributes record, the loader's posts, then the settings. */
final class ShelfView {
	public static function render(shelf:Shelf, posts:Array<Post>, settings:BannerSettings):ServerMarkup {
		return <ul class="shelf"><for {post in posts}><li>{post.title}</li></for></ul>;
	}
}
