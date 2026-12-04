import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

class TitleAttributes {
	@:wpDefault("Untitled")
	public final title = "Untitled";
}

class Main {
	static function edit(props:EditProps<TitleAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>title</div>;
	}

	static function main():Void {
		DynamicBlock.register(TitleAttributes, {
			name: "wordpresshx/title",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			render: cards.markup.CardView.render
		});
	}
}
