package recipe.cards.editor;

import recipe.cards.LatestRecipes;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/** The latest recipes block in the block editor. The server lists the posts (`LatestRecipesList.render`). */
final class LatestRecipesEditor {
	public static function edit(props:EditProps<LatestRecipes>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({})}>
			<p>Latest recipes: {attributes.count}</p>
			<Button onClick={_ -> EditAttributes.set(props, {count: attributes.count + 1})}>Show one more</Button>
		</div>;
	}
}
