package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentClassName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(FAQItem)]
	});
}
