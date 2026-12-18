package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentNameTooLong {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(RecipeIngredient)]
	});
}
