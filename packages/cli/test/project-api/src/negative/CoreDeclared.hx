package negative;

import wordpresshx.WordPress;

final class CoreDeclared {
	public static final content:FilterHook<(content:String) -> String> = Hook.declareFilter("the_content");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(content, NegativeTitles.decorate)]});
}
