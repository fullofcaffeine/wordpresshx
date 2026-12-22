package negative;

import fixture.markup.ThemeColophon;
import fixture.markup.ThemeIndex;
import wordpresshx.I18n.tr;
import wordpresshx.WordPress;

/** The generated PHP translates a menu description with the theme's text domain, so the description is plain text. */
final class ThemeMenuDescriptionTranslated {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("footer", tr("Footer menu"))],
		footer: ThemeColophon.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
