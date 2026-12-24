package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSetSanitizeResult {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(ShelfTask, {name: "ht_task", sanitize: {shelf: Shelves.shorten}})]
	});
}
