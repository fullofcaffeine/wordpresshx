import toggle.Recipe;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.ToggleControl;

class Main {
	static function edit(props:EditProps<Recipe>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<ToggleControl checked={props.attributes.vegetarian} onChange={next -> EditAttributes.set(props, {vegetarian: next})}/>
		</div>;
	}

	static function main():Void {
		DynamicBlock.register(Recipe, {
			name: "wordpresshx/toggle-missing-label",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit
		});
	}
}
