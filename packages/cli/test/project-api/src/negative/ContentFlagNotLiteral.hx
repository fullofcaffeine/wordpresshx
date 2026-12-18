package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentFlagNotLiteral {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hasArchive: "yes"})]
	});
}
