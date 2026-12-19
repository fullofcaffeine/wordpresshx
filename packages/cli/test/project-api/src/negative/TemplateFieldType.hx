package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeRawContent;
import wordpresshx.WordPress;

/** The content WordPress renders is HTML, not text. */
final class TemplateFieldType {
	public static final definition = WordPress.theme({
		templates: [
			Template.of(Index, ThemeIndex.render),
			Template.of(Single, ThemeRawContent.render)
		]
	});
}
