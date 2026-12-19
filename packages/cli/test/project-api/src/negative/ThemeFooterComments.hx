package negative;

import fixture.markup.ThemeCommentsFooter;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A post's comments read in the footer, which takes the site: not a menu location to declare. */
final class ThemeFooterComments {
	public static final definition = WordPress.theme({
		footer: ThemeCommentsFooter.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
