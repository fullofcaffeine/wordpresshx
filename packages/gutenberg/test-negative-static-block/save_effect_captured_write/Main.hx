import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function main():Void {
		var count = 0;
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-captured-write",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: (props:SaveProps<CalloutAttributes>) -> {
				count++;
				return <p>{props.attributes.message}</p>;
			}
		});
	}
}
