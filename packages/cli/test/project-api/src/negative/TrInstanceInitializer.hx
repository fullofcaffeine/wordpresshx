package negative;

import wordpresshx.I18n.tr;
import wordpresshx.WordPress;

final class TrInstanceInitializer {
	final suffix = tr(" (recipe)");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	function new() {}

	public static function label(title:String):String {
		return title + new TrInstanceInitializer().suffix;
	}
}
