package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

final class ThemeRawContent {
	public static function render(post:{final content:String;}):ServerMarkup {
		return <div>{post.content}</div>;
	}
}
