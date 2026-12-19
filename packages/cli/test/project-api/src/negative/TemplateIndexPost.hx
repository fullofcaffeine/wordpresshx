package negative;

import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** Index renders every request without a template of its own, so it gets the Loop's posts, not one post. */
final class TemplateIndexPost {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeSingle.render)]});
}
