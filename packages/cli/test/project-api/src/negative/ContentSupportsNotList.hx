package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSupportsNotList {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {supports: Title})]
	});
}
