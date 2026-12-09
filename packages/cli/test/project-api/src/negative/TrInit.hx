package negative;

import wordpresshx.I18n.tr;
import wordpresshx.WordPress;

final class TrInit {
	static var suffix = "";

	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	static function __init__():Void {
		suffix = tr(" (recipe)");
	}

	public static function label(title:String):String {
		return title + suffix;
	}
}
