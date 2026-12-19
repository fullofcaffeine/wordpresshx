package fixture.markup;

import fixture.theme.MenuSummary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeIndexMenu {
	public static function render(posts:Array<MenuSummary>):ServerMarkup {
		return <ul><for {post in posts}><li>{post.title}{post.footer}</li></for></ul>;
	}
}
