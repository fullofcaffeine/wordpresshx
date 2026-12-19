package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

final class ThemeMenuText {
	public static function render(site:{final primary:String;}):ServerMarkup {
		return <header><p>{site.primary}</p></header>;
	}
}
