package recipe.cards.editor;

import recipe.cards.Recipe;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;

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
			<p className="recipe-card-editor__time">{trn(attributes.minutes, 'Ready in ${attributes.minutes} minute', 'Ready in ${attributes.minutes} minutes')}</p>
			<Button className="recipe-card-editor__longer" onClick={_ -> EditAttributes.set(props, {minutes: attributes.minutes + 5})}>{tr("Add 5 minutes")}</Button>
			<Button className="recipe-card-editor__vegetarian" onClick={_ -> EditAttributes.set(props, {vegetarian: !attributes.vegetarian})}>{attributes.vegetarian ? tr("Vegetarian: yes") : tr("Vegetarian: no")}</Button>
		</div>;
	}
}
