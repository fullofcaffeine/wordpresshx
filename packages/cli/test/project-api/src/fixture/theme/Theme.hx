package fixture.theme;

import fixture.markup.ThemeArchive;
import fixture.markup.ThemeColophon;
import fixture.markup.ThemeFeature;
import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMasthead;
import fixture.markup.ThemeLost;
import fixture.markup.ThemePage;
import fixture.markup.ThemeSearch;
import wordpresshx.WordPress;

/**
	Positive tracer of `WordPress.theme`: metadata, a stylesheet, the four
	typed theme supports, two menu locations (one with a fallback), a header
	that reads the site's logo and the primary menu, a footer that reads the
	footer menu, and a template for each slot: `Index` and `FrontPage` take
	the Loop's posts, `Single` the current post with its featured image,
	`Page` the current page, `Archive` and `Search` the Loop's posts and a
	record of the request's values, and `NotFound` the site with the footer menu.
**/
final class Theme {
	public static final definition = WordPress.theme({
		name: "Quiet Press",
		description: "A quiet reading theme, written in Haxe.",
		version: "1.2.0",
		stylesheet: "assets/theme.css",
		supports: [CustomLogo, PostThumbnails, OpinionatedBlockStyles, ResponsiveEmbeds],
		menus: [
			MenuLocations.of("primary", "Primary menu"),
			MenuLocations.of("footer", "Footer menu", {
				fallback: PageList
			})
		],
		header: ThemeMasthead.render,
		footer: ThemeColophon.render,
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeFeature.render),
			Templates.of(Page, ThemePage.render),
			Templates.of(Archive, ThemeArchive.render),
			Templates.of(FrontPage, ThemeIndex.render),
			Templates.of(Search, ThemeSearch.render),
			Templates.of(NotFound, ThemeLost.render)
		]
	});
}
