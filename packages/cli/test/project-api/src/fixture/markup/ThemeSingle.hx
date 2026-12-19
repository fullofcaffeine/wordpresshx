package fixture.markup;

import fixture.theme.Entry;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeSingle {
	public static function render(post:Entry):ServerMarkup {
		return <article><h1>{post.title}</h1>{post.content}</article>;
	}
}
