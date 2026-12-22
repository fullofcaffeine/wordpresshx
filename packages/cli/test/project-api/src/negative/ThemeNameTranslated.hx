package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.I18n.tr;
import wordpresshx.WordPress;

/** WordPress translates the theme's name from its header, so the name is plain text. */
final class ThemeNameTranslated {
	public static final definition = WordPress.theme({
		name: tr("Quiet Press"),
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
