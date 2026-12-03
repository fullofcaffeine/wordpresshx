package negative;

import wordpresshx.WordPress;

final class MarkupInit {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, NegativeTitles.decorate)]});

	static function __init__():Void {
		fixture.markup.Badge.plain("init");
	}
}
