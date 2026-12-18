package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentCoreKey {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(ThumbnailTask, {name: "ht_task"})]
	});
}
