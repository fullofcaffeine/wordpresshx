package negative;

import fixture.markup.ThemeArchive;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The markup compile checks a template's request record against the theme plan too: here narrowed to one field. */
final class ThemeRendersRequest {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Archive, ThemeArchive.render)
		]
	});
}
