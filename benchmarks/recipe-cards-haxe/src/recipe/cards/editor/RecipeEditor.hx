package recipe.cards.editor;

/** The recipe card in the block editor, in the site's language. The server draws the front end (`RecipeCard.render`). */
final class RecipeEditor {
	public static function edit(props:EditProps<Recipe>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({className: "recipe-card-editor"})}>
			<PlainText
				ariaLabel={tr("Dish")}
				className="recipe-card-editor__dish"
				onChange={next -> EditAttributes.set(props, {dish: next})}
				placeholder={tr("Dish name")}
				value={attributes.dish}
			/>
			<p ariaLive="polite" className="recipe-card-editor__time">{trn(attributes.minutes, 'Ready in ${attributes.minutes} minute', 'Ready in ${attributes.minutes} minutes')}</p>
			<Button className="recipe-card-editor__longer" onClick={_ -> EditAttributes.set(props, {minutes: attributes.minutes + 5})}>{tr("Add 5 minutes")}</Button>
			<ToggleControl
				checked={attributes.vegetarian}
				className="recipe-card-editor__vegetarian"
				label={tr("Vegetarian")}
				onChange={next -> EditAttributes.set(props, {vegetarian: next})}
			/>
		</div>;
	}
}
