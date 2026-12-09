package negative;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrTooManyValues {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		final a = "a";
		final b = "b";
		final c = "c";
		final d = "d";
		return tr('$a and $b and $c and $d and $title');
	}
}
