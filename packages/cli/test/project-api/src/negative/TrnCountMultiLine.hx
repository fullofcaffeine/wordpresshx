package negative;

import wordpresshx.I18n.trn;
import wordpresshx.WordPress;

final class TrnCountMultiLine {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});

	public static function label(title:String):String {
		return trn(switch title {
			case "": "none";
			case _: "some";
		}, '$title item', '$title items');
	}
}
