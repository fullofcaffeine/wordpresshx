package negative;

import fixture.markup.ThemeListPaged;
import wordpresshx.WordPress;

/** The pagination is a value of the request, which a list template reads in its second record, not in each post's. */
final class TemplateListPagination {
	public static final definition = WordPress.theme({
		templates: [Templates.of(Index, ThemeListPaged.render)]
	});
}
