package recipe.cards;

import wordpress.hx.output.ValidatedUrl;
import wordpresshx.api.*;

/** The loaders of the blocks: each reads the recipes that its block's render function shows, published ones only. */
final class BlockRecipes {
	/** The recipe of a card: a list of one, or an empty list when no published recipe has the ID. */
	public static function chosen(card:Card):Array<RecipeFacts<ValidatedUrl>> {
		return [
			for (recipe in Posts.list(Recipe, {ids: [card.recipe]}))
				Kitchen.facts(recipe, (recipe.link : ValidatedUrl))
		];
	}

	/** The newest recipes, as many as the block shows: `Posts.list` reads at least one and at most 100. */
	public static function newest(block:LatestRecipes):Array<RecipeFacts<ValidatedUrl>> {
		return [
			for (recipe in Posts.list(Recipe, {perPage: block.count}))
				Kitchen.facts(recipe, (recipe.link : ValidatedUrl))
		];
	}
}
