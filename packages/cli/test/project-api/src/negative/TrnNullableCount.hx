package negative;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrnNullableCount {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		final count:Null<Int> = title.length;
		return trn(count, 'One item', 'Many items');
	}
}
