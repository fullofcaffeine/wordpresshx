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
			// A whole number in a WordPress comment can exceed the signed Haxe Int range.
			minutes: Math.isFinite(old.minutes) && Std.isOfType(old.minutes, Int) ? old.minutes : 0,
			servings: 1,
			heat: tags.contains("spicy") ? 1 : 0
		};
	}

	/** `"vegan, quick ,lentils"` as `["vegan", "quick", "lentils"]`. */
	static function splitTags(text:String):Array<String> {
		final tags = [];
		final parts = [for (part in text.split(",")) {label: part}];
		for (index in 0...parts.length) {
			parts[index].label = StringTools.trim(parts[index].label).toLowerCase();
			final tag = parts[index].label;
			if (tag != "" && !tags.contains(tag)) {
				final append = (target:Array<String>) -> target.push(tag);
				append(tags);
			}
		}
		return tags;
	}
}
