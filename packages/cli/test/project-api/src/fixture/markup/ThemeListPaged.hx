package fixture.markup;

import fixture.theme.Paginated;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeListPaged {
	public static function render(posts:Array<Paginated>):ServerMarkup {
		return <ul><for {post in posts}><li>{post.title}{post.pagination}</li></for></ul>;
	}
}
