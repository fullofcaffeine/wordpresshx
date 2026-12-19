package fixture.markup;

import fixture.theme.PageEntry;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeListLinks {
	public static function render(posts:Array<PageEntry>):ServerMarkup {
		return <ul><for {post in posts}><li>{post.title}{post.pageLinks}</li></for></ul>;
	}
}
