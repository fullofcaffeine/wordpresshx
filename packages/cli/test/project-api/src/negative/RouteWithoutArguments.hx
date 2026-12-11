package negative;

import wordpresshx.WordPress;

final class RouteWithoutArguments {
	public static final definition = WordPress.plugin({routes: [Rest.get()]});
}
