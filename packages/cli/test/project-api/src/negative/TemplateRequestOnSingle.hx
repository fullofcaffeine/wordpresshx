package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingleRequest;
import wordpresshx.WordPress;

/** Only a template that lists posts takes a second record, of the request's values. */
final class TemplateRequestOnSingle {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeSingleRequest.render)
		]
	});
}
