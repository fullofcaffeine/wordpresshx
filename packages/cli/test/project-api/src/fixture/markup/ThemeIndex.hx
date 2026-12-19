package fixture.markup;

import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeIndex {
	public static function render(posts:Array<Summary>):ServerMarkup {
		return <ul><for {post in posts}><li><a href={post.link}>{post.title}</a></li></for></ul>;
	}
}
