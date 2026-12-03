import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

class TimerAttributes {
	public final minutes = 10 * 3;
}

class Main {
	static function edit(props:EditProps<TimerAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>timer</div>;
	}

	static function main():Void {
		DynamicBlock.register(TimerAttributes, {
			name: "wordpresshx/timer",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			render: cards.markup.CardView.render
		});
	}
}
