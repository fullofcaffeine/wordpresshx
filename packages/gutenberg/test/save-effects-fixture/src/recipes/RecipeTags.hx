package recipes;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit private final class PreviousTags {
	public final previous:Array<String> = [];
}

/** Preserve the order and repetitions of old tags. Normalize stored text and format the display separately. */
@:structInit final class RecipeTags {
	public final tags:Array<String> = [];

	static function edit(props:EditProps<RecipeTags>):BrowserNode {
		return <p>{props.attributes.tags.join(", ")}</p>;
	}

	static function save(props:SaveProps<RecipeTags>):BrowserNode {
		final labels = Lambda.map(props.attributes.tags, tag -> tag.toUpperCase());
		return <p>{labels.join("|")}</p>;
	}

	static function oldSave(props:SaveProps<PreviousTags>):BrowserNode {
		return <aside>Tags</aside>;
	}

	static function migrate(old:PreviousTags):RecipeTags {
		return {tags: Lambda.map(old.previous, tag -> tag.toLowerCase())};
	}

	public static function register():Void {
		StaticBlock.register(RecipeTags, {
			name: "wordpresshx/recipe-tags",
			title: "Recipe tags",
			category: BlockCategory.Text,
			edit: edit,
			save: save,
			deprecations: [
				StaticBlock.deprecated(PreviousTags, {
					version: "1.0.0",
					apiVersion: 3,
					save: oldSave,
					migrate: migrate
				})
			]
		});
	}

	/** The index lists each tag once, in the order it first occurred. */
	static function distinct(tags:Array<String>):Array<String> {
		final seen = new Map<String, Bool>();
		final out:Array<String> = [];
		for (tag in tags) {
			if (!seen.exists(tag)) {
				seen.set(tag, true);
				out.push(tag);
			}
		}
		return out;
	}

	static function saveIndex(props:SaveProps<RecipeTags>):BrowserNode {
		final labels = distinct(props.attributes.tags);
		return <p>{labels.join("|")}</p>;
	}

	static function migrateIndex(old:PreviousTags):RecipeTags {
		return {tags: distinct(old.previous)};
	}

	public static function registerIndex():Void {
		StaticBlock.register(RecipeTags, {
			name: "wordpresshx/recipe-index",
			title: "Recipe index",
			category: BlockCategory.Text,
			edit: edit,
			save: saveIndex,
			deprecations: [
				StaticBlock.deprecated(PreviousTags, {
					version: "1.0.0",
					apiVersion: 3,
					save: oldSave,
					migrate: migrateIndex
				})
			]
		});
	}
}
