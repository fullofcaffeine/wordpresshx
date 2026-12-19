package negative;

import fixture.markup.ThemeListLinks;
import wordpresshx.WordPress;

/** A post's page links belong to a template that shows one post, not to a list. */
final class TemplateListPageLinks {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeListLinks.render)]});
}
