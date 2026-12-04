package negative;

import wordpresshx.WordPress;

final class CoreRefusedFilter {
	public static final classes:FilterHook<(classes:String) -> String> = Hook.declareFilter("body_class");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(classes, NegativeTitles.decorate)]});
}
