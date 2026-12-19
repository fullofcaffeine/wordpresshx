package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMissingRequest;
import wordpresshx.WordPress;

/** A request that found nothing gives the site only: the 404 template takes no record of the request. */
final class TemplateNotFoundRequest {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(NotFound, ThemeMissingRequest.render)
		]
	});
}
