import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		return <p>{props.attributes.message}</p>;
	}

	static function main():Void {
		// Registering without StaticBlock.register would skip the checks.
		wordpress.hx.gutenberg.block._internal.StaticBlockRuntime.register("wordpresshx/save-effect-direct-register", CalloutBlock.edit, save, []);
	}
}
