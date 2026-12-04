import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

class ScaleAttributes {
	public final factor = 1e309;
}

class Main {
	static function edit(props:EditProps<ScaleAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>scale</div>;
	}

	static function main():Void {
		DynamicBlock.register(ScaleAttributes, {
			name: "wordpresshx/scale",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			render: cards.markup.CardView.render
		});
	}
}
