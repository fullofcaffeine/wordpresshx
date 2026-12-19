package fixture.markup;

import fixture.theme.Featured;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeFeature {
	public static function render(post:Featured):ServerMarkup {
		return <article>{post.thumbnail}<h1>{post.title}</h1>{post.content}</article>;
	}
}
