import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

class RatioAttributes {
	@:wpDefault(1.5)
	public final ratio:Float;

	private function new(ratio:Float) {
		this.ratio = ratio;
	}
}

class Main {
	static function edit(props:EditProps<RatioAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>ratio</div>;
	}

	static function main():Void {
		DynamicBlock.register(RatioAttributes, {
			name: "wordpresshx/ratio",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			render: cards.markup.CardView.render
		});
	}
}
