package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSearch;
import wordpresshx.WordPress;

/** The search query is a value of the search results' request, not of an archive's. */
final class TemplateRequestElsewhere {
	public static final definition = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render), Template.of(Archive, ThemeSearch.render)]});
}
