package fixture.hooks;

import wordpresshx.WordPress;

/** Positive tracer: one action and three filters, in a fixed registration order. */
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.action(Hooks.init, countInit),
			Hook.filter(Hooks.theTitle, filterTitle),
			Hook.filter(Hooks.theTitle, Titles.bracketTitle, Priority.of(5)),
			Hook.filter(Hooks.theTitle, Titles.bracketTitle, -20),
			Hook.filter(Hooks.theTitle, filterTitle, Priority.Late)
		]
	});

	static var initCalls = 0;

	public static function countInit():Void {
		initCalls++;
	}

	public static function filterTitle(title:String, postId:Int):String {
		return postId > 0 ? title + ":news" + initCalls : title;
	}
}
