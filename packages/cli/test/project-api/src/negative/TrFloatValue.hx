package negative;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrFloatValue {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		final ratio = 0.5;
		return tr('Ratio $ratio') + title;
	}
}
