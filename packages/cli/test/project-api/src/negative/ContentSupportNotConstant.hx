package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSupportNotConstant {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {supports: [Title, "editor"]})]
	});
}
