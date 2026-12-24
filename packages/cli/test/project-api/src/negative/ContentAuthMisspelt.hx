package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAuthMisspelt {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {auth: {estimate: Capability.custom("edit_theme_optoins")}})]
	});
}
