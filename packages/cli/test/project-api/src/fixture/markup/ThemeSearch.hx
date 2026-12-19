package fixture.markup;

import fixture.theme.SearchPage;
import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeSearch {
	public static function render(posts:Array<Summary>, request:SearchPage):ServerMarkup {
		return <section><h1>{request.searchQuery}</h1><for {post in posts}><a href={post.link}>{post.title}</a></for></section>;
	}
}
