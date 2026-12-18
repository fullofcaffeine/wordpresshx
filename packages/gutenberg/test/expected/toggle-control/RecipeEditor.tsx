import {useBlockProps} from "@wordpress/block-editor"
import {ToggleControl} from "@wordpress/components"
import {Register} from "../genes/Register"
import type {Recipe} from "./Recipe"

/**
 * A block edit view that shows a Bool attribute as the WordPress switch,
 * with each prop that ToggleControlProps binds: checked, className,
 * disabled, help, label and onChange.
 */
export class RecipeEditor {
	static edit(props: { readonly name: string; readonly attributes: Recipe; readonly clientId: string; readonly isSelected: boolean; readonly className?: string; readonly setAttributes: (next: Partial<Recipe>) => void }): JSX.Element {
		const attributes: Recipe = props.attributes;
		return <div {...useBlockProps({"className": "toggle-recipe"})}><ToggleControl checked={attributes.vegetarian} className="toggle-recipe__vegetarian" disabled={false} help="Shown on the card as a tag." label="Vegetarian" onChange={function (next: boolean) {
			props.setAttributes({"vegetarian": next});
		}} /></div>;
	}
	static get __name__(): string {
		return "toggle.RecipeEditor"
	}
	get __class__(): Function {
		return RecipeEditor
	}
}
Register.setHxClass("toggle.RecipeEditor", RecipeEditor);
