package fixture.theme;

import fixture.markup.ThemeFooter;
import fixture.markup.ThemeHeader;
import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/**
	Positive tracer of `WordPress.theme`: metadata, a stylesheet, a header
	that reads two site values, a footer that reads the site's name, an `Index` template
	that takes the Loop's posts and a `Single` template that takes the
	current post.
**/
final class Theme {
	public static final definition = WordPress.theme({
		name: "Quiet Press",
		description: "A quiet reading theme, written in Haxe.",
		version: "1.2.0",
		stylesheet: "assets/theme.css",
		header: ThemeHeader.render,
		footer: ThemeFooter.render,
		templates: [Template.of(Index, ThemeIndex.render), Template.of(Single, ThemeSingle.render)]
	});
}
