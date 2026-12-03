import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

class FilterAttributes {
	public final pattern = ~/^[a-z]+$/;
}

class Main {
	static function edit(props:EditProps<FilterAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>filter</div>;
	}

	static function main():Void {
		DynamicBlock.register(FilterAttributes, {
			name: "wordpresshx/filter",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			render: cards.markup.CardView.render
		});
	}
}
