package fixture.markup;

import fixture.theme.Colophon;
import fixture.theme.SearchPage;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeMissingRequest {
	public static function render(site:Colophon, search:SearchPage):ServerMarkup {
		return <p>Nothing on {site.name} matches {search.searchQuery}.</p>;
	}
}
