package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentWithoutArguments {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of()]
	});
}
