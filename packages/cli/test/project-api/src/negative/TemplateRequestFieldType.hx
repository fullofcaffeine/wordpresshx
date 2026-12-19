package negative;

import fixture.markup.ThemeArchiveRaw;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The pagination is HTML that WordPress rendered, not text. */
final class TemplateRequestFieldType {
	public static final definition = WordPress.theme({
		templates: [
			Template.of(Index, ThemeIndex.render),
			Template.of(Archive, ThemeArchiveRaw.render)
		]
	});
}
