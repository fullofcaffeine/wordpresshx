package quiet.press;

import quiet.press.markup.*;
import wordpresshx.WordPress;

/**
	Quiet Press, a classic WordPress theme declared in Haxe. wphx derives
	`style.css`, `functions.php`, the document shell in `header.php` and
	`footer.php`, `index.php` and `single.php` from this declaration and the
	markup functions it names; WordPress's template hierarchy picks
	`single.php` for a post and `index.php` for every other request.
**/
final class Site {
	public static final definition = WordPress.theme({
		description: "A quiet reading theme, written in Haxe.",
		version: "1.0.0",
		stylesheet: "assets/theme.css",
		header: SiteHeader.render,
		footer: SiteFooter.render,
		templates: [Template.of(Index, Listing.render), Template.of(Single, Article.render)]
	});
}
