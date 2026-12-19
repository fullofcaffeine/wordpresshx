package fixture.markup;

import fixture.theme.FooterNav;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeColophon {
	public static function render(site:FooterNav):ServerMarkup {
		return <footer>{site.footer}<p>{site.name}</p></footer>;
	}
}
