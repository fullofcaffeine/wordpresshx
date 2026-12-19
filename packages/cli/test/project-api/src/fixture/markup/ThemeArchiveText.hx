package fixture.markup;

import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeArchiveText {
	public static function render(posts:Array<Summary>, heading:String):ServerMarkup {
		return <section><h1>{heading}</h1><for {post in posts}><p>{post.title}</p></for></section>;
	}
}
