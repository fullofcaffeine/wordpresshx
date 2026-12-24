package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSetSanitizeText {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(ShelfTask, {name: "ht_task", sanitize: {shelf: Shelves.clean}})]
	});
}
