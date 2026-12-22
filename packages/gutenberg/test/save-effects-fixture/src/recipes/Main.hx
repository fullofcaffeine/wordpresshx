package recipes;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

final class Main {
	public static function main():Void {
		StaticBlock.register(RecipeCard, {
			name: "wordpresshx/recipe-card",
			title: "Recipe card",
			category: BlockCategory.Text,
			edit: RecipeViews.edit,
			save: RecipeViews.save,
			deprecations: [
				StaticBlock.deprecated(OldRecipeCard, {
					version: "1.0.0",
					save: Migrations.save,
					migrate: Migrations.migrate,
					isEligible: Migrations.isEligible
				})
			]
		});
	}
}
