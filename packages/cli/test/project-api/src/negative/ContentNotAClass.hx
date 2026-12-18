package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentNotAClass {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of("Task")]
	});
}
