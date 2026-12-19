package fixture.markup;

import fixture.theme.Masthead;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeMasthead {
	public static function render(site:Masthead):ServerMarkup {
		return <header>{site.customLogo}<a href={site.homeUrl}>{site.name}</a>{site.primary}</header>;
	}
}
