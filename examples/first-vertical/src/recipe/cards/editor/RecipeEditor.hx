package recipe.cards.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/** The recipe card in the block editor. The server draws the front end (`RecipeCard.render`). */
final class RecipeEditor {
	public static function edit(props:EditProps<RecipeAttributes>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({className: "recipe-card-editor"})}>
			<PlainText
				ariaLabel="Dish"
				className="recipe-card-editor__dish"
				onChange={next -> EditAttributes.set(props, selected -> selected.dish, next)}
				placeholder="Dish name"
				value={attributes.dish}
			/>
			<p className="recipe-card-editor__time">Ready in {attributes.minutes} minutes</p>
			<Button className="recipe-card-editor__longer" onClick={_ -> EditAttributes.set(props, selected -> selected.minutes, attributes.minutes + 5)}>Add 5 minutes</Button>
			<Button className="recipe-card-editor__vegetarian" onClick={_ -> EditAttributes.set(props, selected -> selected.vegetarian, !attributes.vegetarian)}>{attributes.vegetarian ? "Vegetarian: yes" : "Vegetarian: no"}</Button>
		</div>;
	}
}
