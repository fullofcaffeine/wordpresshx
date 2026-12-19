package negative;

import fixture.markup.ThemeArchiveSwapped;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The posts come first and the record of the request second, the order in which the template reads them. */
final class TemplateParametersSwapped {
	public static final definition = WordPress.theme({
		templates: [
			Template.of(Index, ThemeIndex.render),
			Template.of(Archive, ThemeArchiveSwapped.render)
		]
	});
}
