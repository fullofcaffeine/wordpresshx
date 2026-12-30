package negative;

import negative.content.Password;
import wordpresshx.WordPress;

final class ContentPasswordHook {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Password)]
	});
}
