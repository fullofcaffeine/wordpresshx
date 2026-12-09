package negative;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrNullableValue {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		final name:Null<String> = title;
		return tr('Hi $name');
	}
}
