package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSlugReserved {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Embed)]
	});
}
