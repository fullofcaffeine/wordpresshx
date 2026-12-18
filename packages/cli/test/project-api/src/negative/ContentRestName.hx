package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentRestName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {name: "media"})]
	});
}
