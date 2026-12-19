package fixture.markup;

import fixture.theme.Entry;
import fixture.theme.SearchPage;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeSingleRequest {
	public static function render(post:Entry, request:SearchPage):ServerMarkup {
		return <article><h1>{post.title}</h1><p>{request.searchQuery}</p></article>;
	}
}
