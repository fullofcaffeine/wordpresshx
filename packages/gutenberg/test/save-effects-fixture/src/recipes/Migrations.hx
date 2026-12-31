package recipes;

/** The recipe card's deprecation 1.0.0: its save view and its migration. */
final class Migrations {
	public static function save(props:wordpress.hx.gutenberg.block.SaveProps<OldRecipeCard>):wordpress.hx.gutenberg.browser.BrowserNode {
		return <article {...wordpress.hx.gutenberg.block.BlockProps.save({className: "recipe-card-v1"})}>
			<h2>{props.attributes.title}</h2>
			<p>{props.attributes.tags}</p>
		</article>;
	}

	public static function migrate(old:OldRecipeCard):RecipeCard {
		final tags = splitTags(old.tags);
		return {
			title: old.title,
			tags: tags,
			minutes: old.minutes,
			servings: 1,
			heat: tags.contains("spicy") ? 1 : 0
		};
	}

	/** `"vegan, quick ,lentils"` as `["vegan", "quick", "lentils"]`. */
	static function splitTags(text:String):Array<String> {
		final tags = [];
		for (part in text.split(",")) {
			final tag = StringTools.trim(part).toLowerCase();
			if (tag != "" && !tags.contains(tag)) {
				final append = (target:Array<String>) -> target.push(tag);
				append(tags);
			}
		}
		return tags;
	}
}
