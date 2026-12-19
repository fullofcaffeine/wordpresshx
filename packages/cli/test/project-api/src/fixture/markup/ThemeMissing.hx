package fixture.markup;

import fixture.theme.Colophon;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeMissing {
	public static function render(site:Colophon):ServerMarkup {
		return <p>Nothing on {site.name} has this address.</p>;
	}
}
