package negative;

import wordpresshx.WordPress;

final class AnonymousCallback {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, (title:String) -> title)]});
}
