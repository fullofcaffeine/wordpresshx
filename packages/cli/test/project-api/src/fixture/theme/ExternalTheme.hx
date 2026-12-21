package fixture.theme;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/**
	Positive tracer of `Templates.external`: a theme that keeps one
	hand-written PHP template, `single.php`, beside a generated `index.php`.
**/
final class ExternalTheme {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "assets/templates/single.php")
		]
	});
}
