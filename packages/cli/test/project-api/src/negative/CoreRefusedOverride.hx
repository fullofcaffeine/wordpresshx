package negative;

import wordpresshx.WordPress;

final class CoreRefusedOverride {
	public static final items:FilterHook<(items:String) -> String> = Hook.declareFilter("dashboard_secondary_items");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(items, NegativeTitles.decorate)]});
}
