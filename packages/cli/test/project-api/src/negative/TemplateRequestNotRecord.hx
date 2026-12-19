package negative;

import fixture.markup.ThemeArchiveText;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The second parameter of a list template is a record of the request's values, not a value of its own. */
final class TemplateRequestNotRecord {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Archive, ThemeArchiveText.render)
		]
	});
}
