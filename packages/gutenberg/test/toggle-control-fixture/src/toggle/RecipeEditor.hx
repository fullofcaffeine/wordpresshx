package toggle;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.ToggleControl;

// test/expected/toggle-control/RecipeEditor.tsx is the TSX that Genes emits
// for this module, checked by hand against ToggleControl's documented use.

/**
	A block edit view that shows a Bool attribute as the WordPress switch,
	with each prop that ToggleControlProps binds: checked, className,
	disabled, help, label and onChange.
**/
final class RecipeEditor {
	public static function edit(props:EditProps<Recipe>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({className: "toggle-recipe"})}>
			<ToggleControl
				checked={attributes.vegetarian}
				className="toggle-recipe__vegetarian"
				disabled={false}
				help="Shown on the card as a tag."
				label="Vegetarian"
				onChange={next -> EditAttributes.set(props, {vegetarian: next})}
			/>
		</div>;
	}
}
