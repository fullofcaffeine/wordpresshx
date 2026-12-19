package fixture.markup;

import fixture.theme.FooterComments;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeCommentsFooter {
	public static function render(site:FooterComments):ServerMarkup {
		return <footer><p>{site.name}</p>{site.comments}</footer>;
	}
}
