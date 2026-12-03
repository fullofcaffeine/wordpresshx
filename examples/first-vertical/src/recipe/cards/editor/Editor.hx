package recipe.cards.editor;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.DynamicBlock;

/**
	The plugin's browser entry: one dynamic block. `render` is the full path
	of the server function, which this entry does not import.
**/
final class Editor {
	public static function main():Void {
		DynamicBlock.register(RecipeAttributes, {
			name: "recipe-cards/recipe",
			title: "Recipe card",
			category: BlockCategory.Widgets,
			description: "A recipe card that the server renders from the dish, the cooking time and the vegetarian flag.",
			icon: "carrot",
			supports: {
				html: false
			},
			edit: RecipeEditor.edit,
			render: recipe.cards.markup.RecipeCard.render
		});
	}
}
