package negative;

import wordpresshx.WordPress;

final class SharedAdapterName {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.filter(Hooks.theTitle, decorate),
			Hook.filter(Hooks.theTitle, NegativeTitles.decorate)
		]
	});

	public static function decorate(title:String):String {
		return title;
	}
}
