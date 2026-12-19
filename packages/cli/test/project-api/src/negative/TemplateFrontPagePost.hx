package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** The front page lists the latest posts or shows one static page, by the site's `show_on_front` setting, so its template takes the Loop's posts. */
final class TemplateFrontPagePost {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(FrontPage, ThemeSingle.render)
		]
	});
}
