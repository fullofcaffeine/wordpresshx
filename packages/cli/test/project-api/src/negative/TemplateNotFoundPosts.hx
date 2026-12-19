package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A request that found nothing has no posts: the 404 template takes the site. */
final class TemplateNotFoundPosts {
	public static final definition = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render), Template.of(NotFound, ThemeIndex.render)]});
}
