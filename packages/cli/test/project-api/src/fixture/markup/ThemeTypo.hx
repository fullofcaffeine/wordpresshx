package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

final class ThemeTypo {
	public static function render(post:{final titel:String;}):ServerMarkup {
		return <h1>{post.titel}</h1>;
	}
}
