package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

final class ThemeMutable {
	public static function render(post:{var title:String;}):ServerMarkup {
		return <h1>{post.title}</h1>;
	}
}
