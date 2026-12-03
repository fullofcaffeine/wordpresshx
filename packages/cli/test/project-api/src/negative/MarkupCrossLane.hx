package negative;

import fixture.markup.Badge;
import wordpresshx.WordPress;

final class MarkupCrossLane {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, NegativeTitles.decorate)]});

	public static function badgeText(title:String):String {
		return Badge.plain(title);
	}
}
