package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeRawContent;
import wordpresshx.WordPress;

/** The content WordPress renders is HTML, not text. */
final class TemplateFieldType {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeRawContent.render)
		]
	});
}
