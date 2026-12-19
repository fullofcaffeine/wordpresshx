package quiet.press;

import quiet.press.markup.*;
import wordpresshx.WordPress;

/**
	Quiet Press, a classic WordPress theme declared in Haxe. wphx derives
	`style.css`, `functions.php`, the document shell in `header.php` and
	`footer.php`, `comments.php`, and one template for each slot below from
	this declaration and the markup functions it names; WordPress's template
	hierarchy picks the template for each request.
**/
final class Site {
	public static final definition = WordPress.theme({
		description: "A quiet reading theme, written in Haxe.",
		version: "1.0.0",
		stylesheet: "assets/theme.css",
		supports: [CustomLogo, PostThumbnails, OpinionatedBlockStyles, ResponsiveEmbeds],
		menus: [
			MenuLocations.of("primary", "Primary menu"),
			MenuLocations.of("footer-menu", "Footer menu", {
				fallback: PageList
			})
		],
		header: SiteHeader.render,
		footer: SiteFooter.render,
		templates: [
			Templates.of(Index, Listing.render),
			Templates.of(Single, Article.render),
			Templates.of(Page, PageView.render),
			Templates.of(Archive, ArchiveView.render),
			Templates.of(FrontPage, FrontView.render),
			Templates.of(Search, SearchView.render),
			Templates.of(NotFound, MissingView.render)
		]
	});
}
