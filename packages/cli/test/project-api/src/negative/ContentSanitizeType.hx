package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSanitizeType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {sanitize: {estimate: Tasks.cleanDue}})]
	});
}
