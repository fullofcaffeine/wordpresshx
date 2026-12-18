package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSlugFeed {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Rss, {hasArchive: true})]
	});
}
