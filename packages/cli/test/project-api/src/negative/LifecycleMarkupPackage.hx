package negative;

import wordpresshx.WordPress;

final class LifecycleMarkupPackage {
	public static final definition = WordPress.plugin({onUninstall: fixture.markup.GreetingIntro.render});
}
