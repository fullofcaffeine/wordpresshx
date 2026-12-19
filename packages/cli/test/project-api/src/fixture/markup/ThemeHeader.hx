package fixture.markup;

import fixture.theme.Brand;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeHeader {
	public static function render(site:Brand):ServerMarkup {
		return <header><a href={site.homeUrl}>{site.name}</a></header>;
	}
}
