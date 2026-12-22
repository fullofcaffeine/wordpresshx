import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	/** A component made once, when the class loads, that keeps its count between saves. */
	static final Counted = counter();

	static function counter():(props:{final text:String;}) -> BrowserNode {
		var count = 0;
		return function(props:{final text:String;}):BrowserNode {
			count++;
			return <strong>{props.text + count}</strong>;
		};
	}

	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		return <p><Counted text={props.attributes.label} /></p>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-tag-static-function",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: save
		});
	}
}
