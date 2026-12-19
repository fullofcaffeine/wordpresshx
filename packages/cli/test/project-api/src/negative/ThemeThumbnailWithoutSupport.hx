package negative;

import fixture.markup.ThemeFeature;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A post's featured image exists only with the theme support `PostThumbnails`. */
final class ThemeThumbnailWithoutSupport {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeFeature.render)
		]
	});
}
