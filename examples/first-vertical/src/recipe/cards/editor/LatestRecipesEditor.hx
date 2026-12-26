package recipe.cards.editor;

/** The latest recipes block in the block editor. The server lists the recipes (`LatestRecipesList.render`). */
final class LatestRecipesEditor {
	public static function edit(props:EditProps<LatestRecipes>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({})}>
			<p ariaAtomic={true} ariaLive="polite">Latest recipes: {attributes.count}</p>
			<Button onClick={_ -> EditAttributes.set(props, {count: attributes.count + 1})}>Show one more</Button>
		</div>;
	}
}
