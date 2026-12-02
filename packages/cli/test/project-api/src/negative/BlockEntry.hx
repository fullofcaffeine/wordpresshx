package negative;

import wordpresshx.WordPress;

final class BlockEntry {
	public static final definition = WordPress.plugin({
		hooks: [
			{
				trace("registering");
				Hook.filter(Hooks.theTitle, decorate);
			}
		]
	});

	public static function decorate(title:String):String {
		return title;
	}
}
