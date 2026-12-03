import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

class SourcedAttributes {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".title")
	@:wpDefault("")
	public final title:String;

	private function new(title:String) {
		this.title = title;
	}
}

class Main {
	static function edit(props:EditProps<SourcedAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>{props.attributes.title}</div>;
	}

	static function main():Void {
		DynamicBlock.register(SourcedAttributes, {
			name: "wordpresshx/sourced",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			render: cards.markup.CardView.render
		});
	}
}
