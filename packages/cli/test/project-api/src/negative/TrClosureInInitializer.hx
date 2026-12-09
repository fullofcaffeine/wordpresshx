package negative;

import wordpresshx.I18n.tr;
import wordpresshx.WordPress;

final class TrClosureInInitializer {
	static final labelled = (title:String) -> title + tr(" (recipe)");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		return labelled(title);
	}
}
