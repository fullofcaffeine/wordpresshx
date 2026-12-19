package fixture.markup;

import fixture.theme.MastheadTypo;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeTypoHeader {
	public static function render(site:MastheadTypo):ServerMarkup {
		return <header><p>{site.name}</p>{site.primray}</header>;
	}
}
