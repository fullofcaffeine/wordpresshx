import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		var text = "";
		try {
			text = props.attributes.message.toUpperCase();
		} catch (error:haxe.Exception) {
			// The message of a JavaScript error is worded by the browser.
			text = error.message;
		}
		return <p>{text}</p>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-catch",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: save
		});
	}
}
