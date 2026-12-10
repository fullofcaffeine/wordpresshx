package negative;

import wordpresshx.WordPress;

final class CallbackVariable {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static final decorate = (title:String) -> title;
}
