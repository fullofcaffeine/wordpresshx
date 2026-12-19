package negative;

import fixture.markup.ThemeArchiveOptional;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The generated template always passes the record of the request that the function declares, so it may not be optional. */
final class TemplateRequestOptional {
	public static final definition = WordPress.theme({
		templates: [
			Template.of(Index, ThemeIndex.render),
			Template.of(Archive, ThemeArchiveOptional.render)
		]
	});
}
