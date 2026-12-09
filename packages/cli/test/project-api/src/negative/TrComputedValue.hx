package negative;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrComputedValue {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		final count = title.length;
		return tr('Total ${count + 1}');
	}
}
