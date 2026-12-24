package negative;

import wordpresshx.WordPress;

/** Compiled as the plugin widget-text (PROJECT_IDS): WordPress filters `widget_<widget>_instance` itself, and `text` is a widget of core. */
final class FireDynamicCoreFilter {
	static final perPage:FilterHook<(count:Int) -> Int> = Hook.declareFilter("widget_text_instance");

	public static function count():Int {
		return perPage.apply(7);
	}
}
