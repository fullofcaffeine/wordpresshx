package fixture.markup;

import fixture.theme.PageEntry;
import wordpress.hx.hxx.ServerMarkup;

final class ThemePage {
	public static function render(post:PageEntry):ServerMarkup {
		return <article><h1>{post.title}</h1>{post.content}{post.pageLinks}</article>;
	}
}
