package negative;

import wordpresshx.WordPress;
import wordpresshx.CoreHooks;

final class FireCoreHook {
	public static function title():String {
		return CoreHooks.theTitle.apply("Pancakes", 7);
	}
}
