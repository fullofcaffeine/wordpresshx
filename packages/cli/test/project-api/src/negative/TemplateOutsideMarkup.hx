package negative;

import wordpresshx.WordPress;

/** Templates are server HXX, so they live in the markup package. */
final class TemplateOutsideMarkup {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, TemplateOutsideMarkup.render)]});

	public static function render():String {
		return "<p>Hello</p>";
	}
}
