package negative;

import fixture.markup.Badge;
import wordpresshx.WordPress;

final class MarkupInlineCrossLane {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, NegativeTitles.decorate)]});

	public static function bracketed(title:String):String {
		return Badge.label(title);
	}
}
