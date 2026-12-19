package fixture.markup;

import fixture.theme.Colophon;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeFooter {
	public static function render(site:Colophon):ServerMarkup {
		return <footer><p>{site.name}</p></footer>;
	}
}
