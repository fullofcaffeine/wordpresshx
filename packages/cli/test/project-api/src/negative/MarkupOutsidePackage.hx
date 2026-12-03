package negative;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

final class MarkupOutsidePackage {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, render)]});

	public static function render(title:String):ServerMarkup {
		return fixture.markup.Badge.decorate(title, 0);
	}
}
