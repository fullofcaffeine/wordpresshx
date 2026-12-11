package toggle;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.DynamicBlock;

/** Compiled with only the static-block catalog: a block's edit view may use ToggleControl. */
final class Main {
	public static function main():Void {
		DynamicBlock.register(Recipe, {
			name: "wordpresshx/toggle-recipe",
			title: "Toggle fixture",
			category: BlockCategory.Widgets,
			edit: RecipeEditor.edit
		});
	}
}
