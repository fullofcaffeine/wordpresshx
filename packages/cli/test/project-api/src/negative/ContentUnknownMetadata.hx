package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentUnknownMetadata {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(OptionTask, {name: "ht_task"})]
	});
}
