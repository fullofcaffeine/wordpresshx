import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		return <p {...BlockProps.edit({className: "callout"})}>{props.attributes.message}</p>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-block-props-edit",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: save
		});
	}
}
