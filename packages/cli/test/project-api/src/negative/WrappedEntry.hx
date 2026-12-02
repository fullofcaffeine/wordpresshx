package negative;

import wordpresshx.WordPress;

final class WrappedEntry {
	public static final definition = WordPress.plugin({hooks: [NegativeTitles.action(Hook.filter(Hooks.theTitle, decorate))]});

	public static function decorate(title:String):String {
		return title;
	}
}
