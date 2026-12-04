package negative;

import wordpresshx.WordPress;

final class DeclaredReviewed {
	public static final title:FilterHook<(title:String) -> String> = Hook.declareFilter("the_title");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(title, NegativeTitles.decorate)]});
}
