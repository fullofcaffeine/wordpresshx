package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentMetaOptionWithoutFields {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Job, {sanitize: {due: Tasks.cleanDue}})]
	});
}
