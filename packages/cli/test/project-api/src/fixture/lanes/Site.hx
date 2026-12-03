package fixture.lanes;

import fixture.markup.Badge;
import wordpresshx.WordPress;

/** Positive tracer: a filter callback from the markup package returns ServerMarkup next to a stock filter. */
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.filter(Hooks.theTitle, Badge.decorate),
			Hook.filter(Hooks.theTitle, shout, Priority.Late)
		]
	});

	public static function shout(title:String):String {
		return title + "!";
	}
}
