package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentOutsideList {
	public static final definition = WordPress.plugin({
		settings: [PostTypes.of(Task)]
	});
}
