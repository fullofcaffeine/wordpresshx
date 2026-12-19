package fixture.theme;

import fixture.markup.ThemeArchive;
import fixture.markup.ThemeFooter;
import fixture.markup.ThemeHeader;
import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMissing;
import fixture.markup.ThemePage;
import fixture.markup.ThemeSearch;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/**
	Positive tracer of `WordPress.theme`: metadata, a stylesheet, a header
	that reads two site values, a footer that reads the site's name, and a
	template for each slot: `Index` and `FrontPage` take the Loop's posts,
	`Single` and `Page` the current post, `Archive` and `Search` the Loop's
	posts and a record of the request's values, and `NotFound` the site.
**/
final class Theme {
	public static final definition = WordPress.theme({
		name: "Quiet Press",
		description: "A quiet reading theme, written in Haxe.",
		version: "1.2.0",
		stylesheet: "assets/theme.css",
		header: ThemeHeader.render,
		footer: ThemeFooter.render,
		templates: [
			Template.of(Index, ThemeIndex.render),
			Template.of(Single, ThemeSingle.render),
			Template.of(Page, ThemePage.render),
			Template.of(Archive, ThemeArchive.render),
			Template.of(FrontPage, ThemeIndex.render),
			Template.of(Search, ThemeSearch.render),
			Template.of(NotFound, ThemeMissing.render)
		]
	});
}
