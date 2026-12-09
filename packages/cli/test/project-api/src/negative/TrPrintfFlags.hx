package negative;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrPrintfFlags {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		return tr("Total %5s") + title;
	}
}
