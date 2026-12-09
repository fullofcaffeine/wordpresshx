package negative;

import wordpresshx.I18n.tr;
import wordpresshx.WordPress;

final class TrStaticInitializer {
	static final suffix = tr(" (recipe)");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		return title + suffix;
	}
}
