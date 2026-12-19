package fixture.markup;

import fixture.theme.FooterNav;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeLost {
	public static function render(site:FooterNav):ServerMarkup {
		return <section><p>Nothing on {site.name} has this address.</p>{site.footer}</section>;
	}
}
