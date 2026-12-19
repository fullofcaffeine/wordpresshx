package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The path names each folder and the file with its exact letter case, which Linux requires and macOS does not. */
final class TemplateExternalCase {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "assets/Templates/Single.php")
		]
	});
}
