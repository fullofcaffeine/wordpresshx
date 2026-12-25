import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

enum Tone {
	@:wpValue("info") Info;
	@:wpValue("warning") Warning;
}

class ToneAttributes {
	public final tone = Tone.Info;
}

class Main {
	static function edit(props:EditProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>tone</div>;
	}

	static function main():Void {
		DynamicBlock.register(ToneAttributes, {
			name: "wordpresshx/tone",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit
		});
	}
}
